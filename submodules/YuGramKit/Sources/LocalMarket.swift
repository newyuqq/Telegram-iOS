import UIKit

/// A separate checkout with no access to a Telegram invoice, payment form or transfer action.
extension YuGram {
    public typealias Artwork = (Data, CGFloat) -> UIView?

    public static func showCollection(account: Int64, artwork: Artwork?) {
        self.presentMarket(LocalGallery(account: account, artwork: artwork))
    }

    public static func showListing(account: Int64, item: YuGramListing, media: Data?, artwork: @escaping Artwork) {
        self.presentMarket(LocalGiftDetail(account: account, item: item, media: media, artwork: artwork))
    }

    private static func presentMarket(_ page: UIViewController) {
        guard var presenter = self.scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return }
        while let next = presenter.presentedViewController { presenter = next }
        guard !presenter.isBeingDismissed, !(presenter is UIAlertController) else { return }
        let navigation = UINavigationController(rootViewController: page)
        navigation.modalPresentationStyle = .formSheet
        presenter.present(navigation, animated: true)
    }
}

private extension LocalCollection {
    var balanceLine: String { "★ " + self.balanceText(.stars) + "    ·    " + self.balanceText(.gram) + " GRAM" }

    // Keep large model descriptions out of UserDefaults. Reuse the Telegram media cache for the art.
    static func file(account: Int64, item: YuGramListing) -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("YuGramNFT/\(account)", isDirectory: true)
            .appendingPathComponent("\(item.id).json")
    }

    static func media(account: Int64, item: YuGramListing) -> Data? {
        guard let url = self.file(account: account, item: item) else { return nil }
        return try? Data(contentsOf: url)
    }
}

private func giftView(artwork: YuGram.Artwork?, media: Data?, side: CGFloat, symbol: String? = nil) -> UIView {
    if let media, let view = artwork?(media, side) {
        view.isUserInteractionEnabled = false
        return view
    }
    let label = UILabel()
    label.text = symbol ?? "◇"
    label.textAlignment = .center
    label.font = .systemFont(ofSize: side * 0.45)
    label.backgroundColor = .tertiarySystemFill
    label.layer.cornerRadius = 16.0
    label.clipsToBounds = true
    return label
}

final class LocalGallery: UICollectionViewController, UICollectionViewDelegateFlowLayout {
    private let account: Int64
    private let artwork: YuGram.Artwork?
    private var entries: [LocalCollection.Purchase] = []
    private var builtins: [Int] = []

    init(account: Int64, artwork: YuGram.Artwork?) {
        self.account = account
        self.artwork = artwork
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 12
        layout.minimumLineSpacing = 18
        layout.sectionInset = UIEdgeInsets(top: 18, left: 16, bottom: 24, right: 16)
        super.init(collectionViewLayout: layout)
        self.title = "Локальные NFT"
    }

    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.collectionView.backgroundColor = .systemGroupedBackground
        self.collectionView.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "NFT")
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(self.close))
    }

    @objc private func close() { self.dismiss(animated: true) }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let wallet = LocalCollection.load(self.account)
        self.entries = wallet.collection.reversed()
        self.builtins = wallet.gifts.filter { LocalCollection.catalog.indices.contains($0) }
        self.navigationItem.prompt = wallet.balanceLine
        if self.entries.isEmpty && self.builtins.isEmpty {
            let caption = UILabel()
            caption.text = "Пока пусто\n\nОткройте маркет подарков Telegram,\nвыберите «Локально» и нажмите на NFT."
            caption.textAlignment = .center
            caption.numberOfLines = 0
            caption.textColor = .secondaryLabel
            caption.font = .preferredFont(forTextStyle: .subheadline)
            self.collectionView.backgroundView = caption
        } else {
            self.collectionView.backgroundView = nil
        }
        self.collectionView.reloadData()
    }

    private var side: CGFloat {
        let width = max(120, self.collectionView.bounds.width - self.collectionView.adjustedContentInset.left - self.collectionView.adjustedContentInset.right - 32)
        let columns = max(1, floor((width + 12) / 146))
        return floor((width + 12) / columns - 12)
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: nil, completion: { [weak self] _ in self?.collectionView.reloadData() })
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        CGSize(width: self.side, height: self.side + 46)
    }

    override func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        self.entries.count + self.builtins.count
    }

    override func collectionView(_ collectionView: UICollectionView, cellForItemAt path: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "NFT", for: path)
        cell.contentView.subviews.forEach { $0.removeFromSuperview() }
        let side = self.side
        let title = UILabel()
        let preview: UIView
        if path.item < self.entries.count {
            let item = self.entries[path.item].item
            title.text = item.name
            preview = giftView(artwork: self.artwork, media: LocalCollection.media(account: self.account, item: item), side: side)
            cell.accessibilityTraits = .button
        } else {
            let gift = LocalCollection.catalog[self.builtins[path.item - self.entries.count]]
            title.text = gift.1
            preview = giftView(artwork: nil, media: nil, side: side, symbol: gift.0)
            cell.accessibilityTraits = .staticText
        }
        cell.isAccessibilityElement = true
        cell.accessibilityLabel = title.text
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        title.textAlignment = .center
        title.numberOfLines = 2
        preview.frame = CGRect(x: 0, y: 0, width: side, height: side)
        title.frame = CGRect(x: 0, y: side + 4, width: side, height: 40)
        cell.contentView.addSubview(preview)
        cell.contentView.addSubview(title)
        return cell
    }

    override func collectionView(_ collectionView: UICollectionView, didSelectItemAt path: IndexPath) {
        collectionView.deselectItem(at: path, animated: true)
        guard path.item < self.entries.count else { return }
        let item = self.entries[path.item].item
        self.navigationController?.pushViewController(LocalGiftDetail(account: self.account, item: item, media: LocalCollection.media(account: self.account, item: item), artwork: self.artwork), animated: true)
    }
}

final class LocalGiftDetail: UITableViewController {
    private let account: Int64
    private let item: YuGramListing
    private let media: Data?
    private let artwork: YuGram.Artwork?
    private var wallet: LocalCollection
    private var owned: Bool { self.wallet.collection.contains { $0.item.id == self.item.id } }
    private var currencies: [LocalCollection.Currency] {
        [LocalCollection.Currency.stars, .gram].filter { self.item.cost($0) != nil }
    }

    init(account: Int64, item: YuGramListing, media: Data?, artwork: YuGram.Artwork?) {
        self.account = account
        self.item = item
        self.media = media
        self.artwork = artwork
        self.wallet = LocalCollection.load(account)
        super.init(style: .insetGrouped)
        self.title = "YuGram · Локально"
    }

    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(self.close))
        let header = UIView(frame: CGRect(x: 0, y: 0, width: self.tableView.bounds.width, height: 264))
        let art = giftView(artwork: self.artwork, media: self.media, side: 172)
        art.frame = CGRect(x: header.bounds.midX - 86, y: 12, width: 172, height: 172)
        art.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin]
        header.addSubview(art)
        let name = UILabel(frame: CGRect(x: 12, y: 193, width: header.bounds.width - 24, height: 32))
        name.autoresizingMask = .flexibleWidth
        name.textAlignment = .center
        name.font = .systemFont(ofSize: 22, weight: .bold)
        name.adjustsFontSizeToFitWidth = true
        name.text = self.item.name
        header.addSubview(name)
        let attributes = UILabel(frame: CGRect(x: 12, y: 227, width: header.bounds.width - 24, height: 36))
        attributes.autoresizingMask = .flexibleWidth
        attributes.textAlignment = .center
        attributes.numberOfLines = 2
        attributes.font = .systemFont(ofSize: 14)
        attributes.textColor = .secondaryLabel
        attributes.text = self.item.attributes.joined(separator: "  ·  ")
        header.addSubview(attributes)
        self.tableView.tableHeaderView = header
    }

    @objc private func close() { self.dismiss(animated: true) }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        self.owned ? "В вашей локальной коллекции" : "Выберите локальную валюту"
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        "Копия видна только вам на этом устройстве. Оригинал остаётся у владельца. Telegram и кошелёк ничего не списывают."
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        self.owned ? 1 : max(1, self.currencies.count)
    }

    override func tableView(_ tableView: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        var content = cell.defaultContentConfiguration()
        content.textProperties.numberOfLines = 0
        content.secondaryTextProperties.numberOfLines = 0
        if self.owned {
            content.image = UIImage(systemName: "checkmark.circle.fill")
            content.imageProperties.tintColor = .systemGreen
            content.text = "Мои локальные NFT"
            content.secondaryText = self.wallet.balanceLine
            cell.accessoryType = .disclosureIndicator
        } else if self.currencies.isEmpty || self.media == nil {
            content.text = self.media == nil ? "Модель недоступна" : "Цена недоступна"
            cell.selectionStyle = .none
        } else {
            let currency = self.currencies[path.row]
            let price = self.item.cost(currency) ?? 0
            let unit = currency == .stars ? "★" : "GRAM"
            content.image = UIImage(systemName: currency == .stars ? "star.fill" : "diamond.fill")
            content.imageProperties.tintColor = currency == .stars ? .systemOrange : .systemBlue
            content.text = "Купить за " + YuGramListing.format(price) + " " + unit
            content.secondaryText = "Локальный баланс · " + self.wallet.balanceText(currency) + " " + unit
            cell.accessoryType = .disclosureIndicator
        }
        cell.contentConfiguration = content
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt path: IndexPath) {
        tableView.deselectRow(at: path, animated: true)
        if self.owned {
            if let navigation = self.navigationController, navigation.viewControllers.first is LocalGallery {
                navigation.popToRootViewController(animated: true)
            } else {
                self.navigationController?.setViewControllers([LocalGallery(account: self.account, artwork: self.artwork)], animated: true)
            }
            return
        }
        guard self.currencies.indices.contains(path.row), let media = self.media else { return }
        let currency = self.currencies[path.row]
        guard let amount = self.item.cost(currency) else { return }
        let unit = currency == .stars ? "★" : "GRAM"
        let price = YuGramListing.format(amount) + " " + unit
        let enough = self.wallet.balance(currency) >= amount
        let dialog = UIAlertController(title: enough ? "Купить локальную копию?" : "Недостаточно " + unit,
            message: enough ? self.item.name + "\n" + price + " с локального баланса YuGram" : "Пополните локальный баланс бесплатно в настройках YuGram.", preferredStyle: .alert)
        if enough {
            dialog.addAction(UIAlertAction(title: "Купить за " + price, style: .default) { [weak self] _ in
                self?.purchase(currency, media: media)
            })
        }
        dialog.addAction(UIAlertAction(title: enough ? "Отмена" : "ОК", style: .cancel))
        self.present(dialog, animated: true)
    }

    private func purchase(_ currency: LocalCollection.Currency, media: Data) {
        var current = LocalCollection.load(self.account)
        guard current.purchase(self.item, using: currency),
              let file = LocalCollection.file(account: self.account, item: self.item) else {
            self.wallet = LocalCollection.load(self.account)
            self.tableView.reloadData()
            return
        }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try media.write(to: file, options: .atomic)
            guard current.save(self.account) else { throw CocoaError(.fileWriteUnknown) }
        } catch {
            let error = UIAlertController(title: "Не удалось сохранить NFT", message: "Баланс не изменён.", preferredStyle: .alert)
            error.addAction(UIAlertAction(title: "ОК", style: .default))
            self.present(error, animated: true)
            return
        }
        self.wallet = current
        self.tableView.reloadData()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        NotificationCenter.default.post(name: YuGram.preferencesChanged, object: nil)
    }
}

/// One session per store. Opening a different store always starts in Telegram mode.
public final class YuGramMarketBar: UIView {
    public static let height: CGFloat = 48
    private let modes = UISegmentedControl(items: ["Telegram", "Локально"])
    private let gallery = UIButton(type: .system)
    public var isLocal: Bool { self.modes.selectedSegmentIndex == 1 }
    public var changed: (() -> Void)?
    public var openCollection: (() -> Void)?

    public override init(frame: CGRect) {
        super.init(frame: frame)
        self.modes.selectedSegmentIndex = 0
        self.modes.accessibilityLabel = "Режим маркета"
        self.modes.addTarget(self, action: #selector(self.switchMode), for: .valueChanged)
        self.addSubview(self.modes)
        self.gallery.setTitle("Мои NFT", for: .normal)
        self.gallery.accessibilityLabel = "Локальные NFT YuGram"
        self.gallery.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        self.gallery.addTarget(self, action: #selector(self.open), for: .touchUpInside)
        self.addSubview(self.gallery)
    }

    required init?(coder: NSCoder) { return nil }

    public override func layoutSubviews() {
        super.layoutSubviews()
        let width = min(420, self.bounds.width)
        let start = floor((self.bounds.width - width) / 2)
        self.modes.frame = CGRect(x: start, y: 7, width: max(0, width - 84), height: 34)
        self.gallery.frame = CGRect(x: start + width - 80, y: 2, width: 80, height: 44)
    }

    @objc private func switchMode() { self.changed?() }
    @objc private func open() { self.openCollection?() }
}
