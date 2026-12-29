import Foundation
import Postbox
import SwiftSignalKit

/// A received deletion still removes the original id. Keeping the local copy outside the
/// cloud namespace prevents it from being validated, counted as unread or sent again.
enum YuGramDeletedMessages {
    private static let key = ValueBoxKey("YuGram.keepDeletedMessages.v1")
    private struct Preference: Codable {
        let enabled: Bool
    }

    static func enabled(_ transaction: Transaction) -> Bool {
        return transaction.getPreferencesEntry(key: key)?.get(Preference.self)?.enabled ?? false
    }

    static func setEnabled(_ enabled: Bool, transaction: Transaction) {
        transaction.updatePreferencesEntry(key: key) { _ in
            return PreferencesEntry(Preference(enabled: enabled))
        }
    }

    static func localId(_ id: MessageId) -> MessageId {
        return MessageId(peerId: id.peerId, namespace: Namespaces.Message.YuGramDeleted, id: id.id)
    }

    private static func snapshot(_ message: Message) -> StoreMessage? {
        guard message.flags.contains(.Incoming),
              message.minAutoremoveOrClearTimeout == nil,
              !message.attributes.contains(where: { $0 is EphemeralMessageAttribute || $0 is EphemeralReplacementMessageAttribute }),
              !message.media.contains(where: { $0 is TelegramMediaAction || $0 is TelegramMediaExpiredContent }) else {
            return nil
        }

        // Carry formatting and protection, never callbacks, pending operations, reactions or live data.
        let attributes = message.attributes.filter {
            $0 is TextEntitiesMessageAttribute || $0 is RichTextMessageAttribute ||
            $0 is MediaSpoilerMessageAttribute || $0 is InvertMediaMessageAttribute ||
            $0 is RestrictedContentMessageAttribute || $0 is AuthorSignatureMessageAttribute
        }
        let media = message.media.filter { item in
            if let map = item as? TelegramMediaMap {
                return map.liveBroadcastingTimeout == nil
            }
            return item is TelegramMediaImage || item is TelegramMediaFile || item is TelegramMediaContact || item is TelegramMediaDice
        }
        var text = message.text
        if text.isEmpty, let poll = message.media.first(where: { $0 is TelegramMediaPoll }) as? TelegramMediaPoll {
            text = ([poll.text] + poll.options.map { "• " + $0.text }).joined(separator: "\n")
        }
        guard !text.isEmpty || !media.isEmpty || attributes.contains(where: { $0 is RichTextMessageAttribute }) else {
            return nil
        }
        var flags: StoreMessageFlags = [.Incoming]
        if message.isCopyProtected() {
            flags.insert(.CopyProtected)
        }
        if message.flags.contains(.IsForumTopic) {
            flags.insert(.IsForumTopic)
        }
        return StoreMessage(
            id: localId(message.id), customStableId: nil, globallyUniqueId: nil,
            groupingKey: nil, threadId: message.threadId, timestamp: message.timestamp,
            flags: flags, tags: [], globalTags: [], localTags: [.yuGramDeleted],
            forwardInfo: nil, authorId: message.author?.id, text: text, attributes: attributes, media: media
        )
    }

    /// Only called on incoming deletes, in the same transaction that removes the originals.
    /// The caller excludes these resources from immediate cache eviction. Normal cache limits still apply.
    @discardableResult
    static func capture(transaction: Transaction, ids: [MessageId]) -> Set<MediaResourceId> {
        guard !ids.isEmpty, enabled(transaction) else { return [] }
        var copies: [StoreMessage] = []
        var seen = Set<MessageId>()
        var resources: [MediaResourceId] = []
        for id in ids {
            guard id.namespace == Namespaces.Message.Cloud || id.namespace == Namespaces.Message.SecretIncoming,
                  seen.insert(id).inserted, let message = transaction.getMessage(id),
                  let copy = snapshot(message) else {
                continue
            }
            for item in copy.media {
                addMessageMediaResourceIdsToRemove(media: item, resourceIds: &resources)
            }
            if !transaction.messageExists(id: localId(id)) {
                copies.append(copy)
            }
        }
        if !copies.isEmpty {
            let _ = transaction.addMessages(copies, location: .Random)
        }
        return Set(resources)
    }

    static func remove(ids: [MessageId]?, transaction: Transaction, mediaBox: MediaBox) {
        let ids = (ids ?? transaction.getMessageIdsWithLocalTag(.yuGramDeleted)).filter {
            $0.namespace == Namespaces.Message.YuGramDeleted
        }
        if !ids.isEmpty {
            _internal_deleteMessages(transaction: transaction, mediaBox: mediaBox, ids: ids)
        }
    }
}

public extension TelegramEngine.Messages {
    func yuGramKeepDeletedMessages() -> Signal<Bool, NoError> {
        return self.account.postbox.transaction { transaction in
            return YuGramDeletedMessages.enabled(transaction)
        }
    }

    func setYuGramKeepDeletedMessages(_ enabled: Bool) -> Signal<Void, NoError> {
        return self.account.postbox.transaction { transaction in
            YuGramDeletedMessages.setEnabled(enabled, transaction: transaction)
        }
    }

    func removeYuGramDeletedMessages(ids: [MessageId]?) -> Signal<Void, NoError> {
        let postbox = self.account.postbox
        return postbox.transaction { transaction in
            YuGramDeletedMessages.remove(ids: ids, transaction: transaction, mediaBox: postbox.mediaBox)
        }
    }
}
