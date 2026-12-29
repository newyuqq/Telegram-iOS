import Postbox
import TelegramApi
import XCTest
@testable import TelegramCore

/// Exercise the normal update replay paths for global and channel deletions. For secret chats,
/// enter at the transaction boundary used after the service message has been decrypted.
final class YuGramDeletedMessagesTests: StateSyncTestCase {
    private func enable(_ value: Bool = true) {
        self.fixture.transaction { transaction -> Void in
            YuGramDeletedMessages.setEnabled(value, transaction: transaction)
        }
    }

    private func taggedCopies() -> [MessageId] {
        return self.fixture.transaction { transaction in
            return transaction.getMessageIdsWithLocalTag(.yuGramDeleted)
        } ?? []
    }

    private func pushGlobalDeletion(_ ids: [Int32], pts: Int32) {
        self.server.push(StateSyncApi.updates([
            .updateDeleteMessages(.init(messages: ids, pts: pts, ptsCount: 1))
        ], date: self.baseDate + pts, seq: 0))
        self.drainOperationQueue()
        XCTAssertEqual(self.fixture.accountState()?.state?.pts, pts)
    }

    private func captureAndDelete(_ ids: [MessageId]) {
        let mediaBox = self.fixture.postbox.mediaBox
        self.fixture.transaction { transaction -> Void in
            let retained = YuGramDeletedMessages.capture(transaction: transaction, ids: ids)
            _internal_deleteMessages(transaction: transaction, mediaBox: mediaBox, ids: ids, preservingMedia: retained)
        }
    }

    func testOptInIsPerPostboxAndDisablingDoesNotRemoveEarlierCopies() throws {
        let user = self.seedUserChat(200)
        self.storeHistoryFillMessages(peerId: user, ids: [10, 11, 12])
        self.launchIdle()
        XCTAssertEqual(self.fixture.transaction(YuGramDeletedMessages.enabled), false)
        self.pushGlobalDeletion([10], pts: 101)
        XCTAssertNil(self.fixture.message(self.messageId(user, 10)))
        XCTAssertTrue(self.taggedCopies().isEmpty)

        self.enable()
        self.pushGlobalDeletion([11], pts: 102)
        let copy = YuGramDeletedMessages.localId(self.messageId(user, 11))
        XCTAssertEqual(self.fixture.message(copy)?.text, "stored")

        let other = try StateSyncFixture(name: "yu-gram-other")
        defer { XCTAssertTrue(other.close()) }
        XCTAssertEqual(other.transaction(YuGramDeletedMessages.enabled), false)
        XCTAssertNil(other.message(copy))

        self.enable(false)
        self.pushGlobalDeletion([12], pts: 103)
        XCTAssertNil(self.fixture.message(self.messageId(user, 12)))
        XCTAssertEqual(self.taggedCopies(), [copy])
        XCTAssertEqual(self.fixture.message(copy)?.text, "stored")
    }

    func testGlobalDeletionInPrivateChatAndBasicGroupRemovesOriginalIds() throws {
        let user = self.seedUserChat(200)
        let group = self.seedHistoryFillGroup(300)
        self.storeHistoryFillMessages(peerId: user, ids: [10], text: "private")
        self.storeHistoryFillMessages(peerId: group, ids: [11], text: "group", authorId: user)
        self.enable()
        self.launchIdle()
        self.pushGlobalDeletion([10, 11], pts: 101)

        for (id, text) in [(self.messageId(user, 10), "private"), (self.messageId(group, 11), "group")] {
            XCTAssertNil(self.fixture.message(id))
            let copy = try XCTUnwrap(self.fixture.message(YuGramDeletedMessages.localId(id)))
            XCTAssertEqual(copy.id.namespace, Namespaces.Message.YuGramDeleted)
            XCTAssertEqual(copy.id.peerId, id.peerId)
            XCTAssertEqual(copy.author?.id, user)
            XCTAssertEqual(copy.timestamp, self.baseDate + id.id)
            XCTAssertEqual(copy.text, text)
            XCTAssertTrue(copy.flags.contains(.Incoming))
            XCTAssertFalse(copy.flags.contains(.CountedAsIncoming))
        }
        XCTAssertEqual(self.fixture.transaction { $0.messageIdsForGlobalIds([10, 11]) }, [])
    }

    func testChannelAndForumCopiesWithSameMessageNumberStaySeparate() throws {
        let channel = self.seedChannel(301, pts: 50, storedMessageId: 10)
        let forum = StateSyncFixture.channelPeerId(302)
        let group = StateSyncFixture.makeChannel(id: forum, accessHash: 1, title: "Forum", isBroadcast: false).withUpdatedFlags([.isForum])
        self.fixture.seedChannel(group, state: ChannelState(pts: 50, invalidatedPts: nil, synchronizedUntilMessageId: nil))
        self.fixture.seedChat(peerId: forum)
        let topicId = self.messageId(forum, 10)
        let entity = MessageTextEntity(range: 0 ..< 5, type: .Bold)
        let post = StoreMessage(
            id: topicId, customStableId: nil, globallyUniqueId: nil, groupingKey: nil, threadId: 5, timestamp: self.baseDate,
            flags: [.Incoming, .IsForumTopic, .CopyProtected], tags: [], globalTags: [], localTags: [],
            forwardInfo: nil, authorId: forum, text: "topic", attributes: [TextEntitiesMessageAttribute(entities: [entity])], media: []
        )
        self.fixture.transaction { transaction -> Void in
            let _ = transaction.addMessages([post], location: .Random)
        }
        self.enable()
        self.launchIdle()
        self.server.push(StateSyncApi.updates([
            StateSyncApi.updateDeleteChannelMessages(channelId: 301, messages: [10], pts: 51, ptsCount: 1),
            StateSyncApi.updateDeleteChannelMessages(channelId: 302, messages: [10], pts: 51, ptsCount: 1)
        ], date: self.baseDate + 2, seq: 0))
        self.drainOperationQueue()

        let channelId = self.messageId(channel, 10)
        XCTAssertNil(self.fixture.message(channelId))
        XCTAssertNil(self.fixture.message(topicId))
        XCTAssertEqual(self.fixture.message(YuGramDeletedMessages.localId(channelId))?.text, "stored")
        let copy = try XCTUnwrap(self.fixture.message(YuGramDeletedMessages.localId(topicId)))
        XCTAssertEqual(copy.threadId, 5)
        XCTAssertEqual(copy.text, "topic")
        XCTAssertTrue(copy.flags.contains(.IsForumTopic))
        XCTAssertTrue(copy.flags.contains(.CopyProtected))
        XCTAssertEqual((copy.attributes.first as? TextEntitiesMessageAttribute)?.entities, [entity])
        XCTAssertEqual(self.taggedCopies().count, 2)
    }

    func testSecretIncomingKeepsOnlyUntimedMessages() throws {
        let user = self.seedUserChat(200)
        let secret = PeerId(namespace: Namespaces.Peer.SecretChat, id: ._internalFromInt64Value(400))
        self.fixture.seedPeers([TelegramSecretChat(id: secret, creationDate: self.baseDate, regularPeerId: user, accessHash: 1, role: .participant, embeddedState: .active, messageAutoremoveTimeout: nil)])
        let ids = [Int32(1), 2].map { MessageId(peerId: secret, namespace: Namespaces.Message.SecretIncoming, id: $0) }
        let messages = ids.map { id -> StoreMessage in
            let attributes: [MessageAttribute] = id.id == 1 ? [] : [AutoremoveTimeoutMessageAttribute(timeout: 30, countdownBeginTime: nil)]
            return StoreMessage(
                id: id, customStableId: nil, globallyUniqueId: Int64(id.id), groupingKey: nil, threadId: nil, timestamp: self.baseDate + id.id,
                flags: [.Incoming], tags: [], globalTags: [], localTags: [], forwardInfo: nil,
                authorId: user, text: "secret", attributes: attributes, media: []
            )
        }
        self.fixture.transaction { transaction -> Void in
            let _ = transaction.addMessages(messages, location: .Random)
        }
        self.enable()
        XCTAssertNotNil(self.fixture.message(ids[1]))
        self.captureAndDelete(ids)
        for id in ids {
            XCTAssertNil(self.fixture.message(id))
        }
        let copy = try XCTUnwrap(self.fixture.message(YuGramDeletedMessages.localId(ids[0])))
        XCTAssertEqual(copy.text, "secret")
        XCTAssertNil(copy.globallyUniqueId)
        XCTAssertEqual(self.taggedCopies(), [copy.id])
    }

    func testOutgoingTimedViewOnceEphemeralAndMissingMessagesAreSkipped() {
        let user = self.seedUserChat(200)
        self.fixture.storeMessage(peerId: user, id: 10, timestamp: self.baseDate, authorId: StateSyncFixture.accountPeerId, text: "sent", incoming: false)
        self.storeHistoryFillMessages(peerId: user, ids: [11], attributes: [AutoremoveTimeoutMessageAttribute(timeout: 86400, countdownBeginTime: nil)])
        self.storeHistoryFillMessages(peerId: user, ids: [12], attributes: [AutoclearTimeoutMessageAttribute(timeout: viewOnceTimeout, countdownBeginTime: nil)])
        self.storeHistoryFillMessages(peerId: user, ids: [13], attributes: [EphemeralMessageAttribute(receiverId: 1000)])
        self.enable()
        let ids = (Int32(10) ... 13).map { self.messageId(user, $0) }
        for id in ids {
            XCTAssertNotNil(self.fixture.message(id))
        }
        self.captureAndDelete(ids + [self.messageId(user, 14)])
        for id in ids {
            XCTAssertNil(self.fixture.message(id))
        }
        XCTAssertTrue(self.taggedCopies().isEmpty)
    }

    func testLocalCopyStaysInHistoryWithoutBecomingAnUnreadCloudMessage() {
        let peerId = self.seedUserChat(200)
        self.storeHistoryFillMessages(peerId: peerId, ids: [10, 11, 12])
        self.fixture.removeAllHoles(peerId: peerId)
        self.fixture.seedReadState(peerId: peerId, maxIncomingReadId: 12, maxOutgoingReadId: 0, maxKnownId: 12, count: 0)
        self.enable()
        let original = self.messageId(peerId, 11)
        let mediaBox = self.fixture.postbox.mediaBox
        self.fixture.transaction { transaction -> Void in
            deleteStoredMessagesAsReceivedDeletion(transaction: transaction, mediaBox: mediaBox, ids: [original])
        }
        let visible = self.fixture.transaction { transaction in
            return transaction.getMessagesHistoryViewState(
                input: .single(peerId: peerId, threadId: nil), ignoreMessagesInTimestampRange: nil,
                ignoreMessageIds: [], count: 20, clipHoles: true, anchor: .upperBound,
                namespaces: .not(Namespaces.Message.allNonRegular)
            ).entries.map { $0.message.id }
        }
        XCTAssertEqual(visible, [self.messageId(peerId, 10), YuGramDeletedMessages.localId(original), self.messageId(peerId, 12)])
        XCTAssertEqual(self.fixture.combinedReadState(peerId)?.count, 0)
        XCTAssertNil(self.fixture.message(original))
    }

    func testRepeatedCaptureAndRemovingOneOrAllCopiesNeverDeleteLiveMessages() {
        let user = self.seedUserChat(200)
        self.storeHistoryFillMessages(peerId: user, ids: [10, 11, 12])
        self.enable()
        let first = self.messageId(user, 10)
        let second = self.messageId(user, 11)
        let live = self.messageId(user, 12)
        let firstCopy = YuGramDeletedMessages.localId(first)
        let secondCopy = YuGramDeletedMessages.localId(second)
        self.fixture.transaction { transaction -> Void in
            YuGramDeletedMessages.capture(transaction: transaction, ids: [first, first, second])
        }
        self.captureAndDelete([first, second])
        XCTAssertEqual(self.taggedCopies().sorted(), [firstCopy, secondCopy])
        let mediaBox = self.fixture.postbox.mediaBox
        self.fixture.transaction { transaction -> Void in
            YuGramDeletedMessages.remove(ids: [firstCopy, live], transaction: transaction, mediaBox: mediaBox)
        }
        XCTAssertNil(self.fixture.message(firstCopy))
        XCTAssertEqual(self.taggedCopies(), [secondCopy])
        XCTAssertNotNil(self.fixture.message(live))
        self.fixture.transaction { transaction -> Void in
            YuGramDeletedMessages.remove(ids: nil, transaction: transaction, mediaBox: mediaBox)
        }
        XCTAssertNil(self.fixture.message(secondCopy))
        XCTAssertTrue(self.taggedCopies().isEmpty)
        XCTAssertNotNil(self.fixture.message(live))
    }
}
