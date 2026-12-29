import Postbox
import XCTest
@testable import TelegramCore

final class YuGramGhostModeTests: XCTestCase {
    private let user = PeerId(namespace: Namespaces.Peer.CloudUser, id: ._internalFromInt64Value(1))
    private let topic = PeerActivitySpace(peerId: PeerId(namespace: Namespaces.Peer.CloudChannel, id: ._internalFromInt64Value(2)), category: .thread(123))
    private let secret = PeerActivitySpace(peerId: PeerId(namespace: Namespaces.Peer.SecretChat, id: ._internalFromInt64Value(3)), category: .global)

    func testHiddenOnLaunchAndEachForegroundEntry() {
        var presence = OutboundAccountPresence()
        XCTAssertNil(presence.update(active: false, ghostMode: true))
        XCTAssertEqual(presence.update(active: true, ghostMode: true), false)
        XCTAssertFalse(presence.isOnline)
        XCTAssertNil(presence.update(active: true, ghostMode: true))
        XCTAssertNil(presence.update(active: false, ghostMode: true))
        XCTAssertEqual(presence.update(active: true, ghostMode: true), false)
    }

    func testSwitchingGhostModeWhileActiveAndInactive() {
        var presence = OutboundAccountPresence()
        XCTAssertEqual(presence.update(active: true, ghostMode: false), true)
        XCTAssertTrue(presence.isOnline)
        XCTAssertEqual(presence.update(active: true, ghostMode: true), false)
        XCTAssertFalse(presence.isOnline)
        XCTAssertEqual(presence.update(active: true, ghostMode: false), true)
        XCTAssertEqual(presence.update(active: false, ghostMode: false), false)
        XCTAssertNil(presence.update(active: false, ghostMode: true))
        XCTAssertNil(presence.update(active: false, ghostMode: false))
    }

    func testNeverStartTypingWhenHidden() {
        let context = ManagedLocalTypingActivitiesContext()
        defer { context.dispose() }
        let activities: [PeerInputActivity] = [.typingText, .recordingVoice, .recordingInstantVideo, .choosingSticker]
        for activity in activities {
            let record = [(self.user, PeerInputActivityRecord(activity: activity, updateId: 1))]
            let changes = context.update(activities: [self.topic: record, self.secret: record], ghostMode: true)
            XCTAssertTrue(changes.start.isEmpty)
            XCTAssertTrue(changes.dispose.isEmpty)
        }
    }

    func testCancelOnlyPreviouslyVisibleTypingOnceAndResume() {
        let context = ManagedLocalTypingActivitiesContext()
        defer { context.dispose() }
        let typing = [(self.user, PeerInputActivityRecord(activity: .typingText, updateId: 1))]
        let input = [self.topic: typing, self.secret: typing]
        XCTAssertEqual(context.update(activities: input, ghostMode: false).start.count, 2)
        let stopped = context.update(activities: input, ghostMode: true)
        XCTAssertEqual(Set(stopped.start.map { $0.0 }), Set(input.keys))
        XCTAssertTrue(stopped.start.allSatisfy { $0.1 == nil })
        XCTAssertEqual(stopped.dispose.count, 2)
        let moreTyping = [(self.user, PeerInputActivityRecord(activity: .typingText, updateId: 2))]
        XCTAssertTrue(context.update(activities: [self.topic: moreTyping, self.secret: moreTyping], ghostMode: true).start.isEmpty)
        let resumed = context.update(activities: input, ghostMode: false)
        XCTAssertEqual(resumed.start.count, 2)
        XCTAssertTrue(resumed.start.allSatisfy { $0.1?.activity == .typingText })
        XCTAssertEqual(context.update(activities: [:], ghostMode: false).dispose.count, 2)
    }

    func testExplicitUploadsAndCallsRemainAvailable() {
        let context = ManagedLocalTypingActivitiesContext()
        defer { context.dispose() }
        let call = PeerActivitySpace(peerId: self.topic.peerId, category: .voiceChat)
        let records = [
            self.topic: [(self.user, PeerInputActivityRecord(activity: .typingText, updateId: 1)), (self.user, PeerInputActivityRecord(activity: .uploadingPhoto(progress: 10), updateId: 2))],
            call: [(self.user, PeerInputActivityRecord(activity: .speakingInGroupCall(timestamp: 1), updateId: 3))]
        ]
        let changes = context.update(activities: records, ghostMode: true)
        XCTAssertEqual(changes.start.count, 2)
        XCTAssertTrue(changes.start.contains { $0.0 == self.topic && $0.1?.activity == .uploadingPhoto(progress: 10) })
        XCTAssertTrue(changes.start.contains { $0.0 == call && $0.1?.activity == .speakingInGroupCall(timestamp: 1) })
    }
}
