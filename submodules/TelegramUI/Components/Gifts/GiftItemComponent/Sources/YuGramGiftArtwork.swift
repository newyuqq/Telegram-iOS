import UIKit
import AccountContext
import ComponentFlow
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData

/// Use the same visual attributes and renderer as Telegram's collectible previews.
/// The local store never receives the owner, sender, original message or listing credentials.
public enum YuGramGiftArtwork {
    public static func encode(_ gift: StarGift.UniqueGift) -> Data? {
        let visuals = gift.attributes.filter { attribute in
            if case .originalInfo = attribute { return false }
            return true
        }
        guard visuals.contains(where: { if case .model = $0 { return true }; return false }) else { return nil }
        return try? JSONEncoder().encode(visuals)
    }

    public static func renderer(context: AccountContext) -> (Data, CGFloat) -> UIView? {
        return { data, side in
            guard let attributes = try? JSONDecoder().decode([StarGift.UniqueGift.Attribute].self, from: data) else { return nil }
            let presentation = context.sharedContext.currentPresentationData.with { $0 }
            let host = ComponentHostView<Empty>()
            let size = CGSize(width: side, height: side)
            host.frame = CGRect(origin: .zero, size: size)
            let _ = host.update(
                transition: .immediate,
                component: AnyComponent(GiftItemComponent(
                    context: context, theme: presentation.theme, strings: presentation.strings,
                    subject: .preview(attributes: attributes, rarity: nil),
                    ribbon: GiftItemComponent.Ribbon(text: "Локально", color: .blue),
                    mode: .thumbnail
                )),
                environment: {},
                containerSize: size
            )
            return host
        }
    }
}
