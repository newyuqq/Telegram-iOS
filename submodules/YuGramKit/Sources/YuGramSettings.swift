import UIKit

final class YuGramSettings: UITableViewController {
    private enum Row {
        case toggle(String, String, String, Bool)
        case keepDeletedMessages
        case removeDeletedMessages
        case menu(String, String, String, [(String, String)])
        case buy(LocalCollection.Currency)
        case gift(Int)
        case collection
        case device
        case pair
    }

    private struct Section {
        let title: String
        let rows: [Row]
        let note: String
    }

    private static let voices = [
        ("off", "Обычный"), ("low", "Ниже"), ("high", "Выше"),
        ("robot", "Робот"), ("echo", "Эхо"), ("radio", "Рация"),
        ("giant", "Гигант"), ("helium", "Гелий"), ("tremolo", "Тремоло"),
        ("crush", "8 бит"), ("chorus", "Хор"), ("cave", "Пещера")
    ]

    private let account: Int64
    private var keepDeletedMessages: Bool
    private let setKeepDeletedMessages: (Bool) -> Void
    private let removeDeletedMessages: () -> Void
    private let artwork: YuGram.Artwork?
    private var wallet: LocalCollection
    private let sections = [
        Section(title: "Приватность", rows: [
            .toggle("ghost", "Режим призрака", "eye.slash.fill", false)
        ], note: "YuGram скрывает статусы «в сети» и «печатает», запись голоса и видеокружков, а также автоматические отметки о прочтении. Отправленные сообщения и другие сеансы могут выдать вашу активность."),
        Section(title: "Удалённые сообщения", rows: [
            .keepDeletedMessages,
            .removeDeletedMessages
        ], note: "После удаления уже полученные входящие сообщения остаются на устройстве во всех чатах аккаунта. Сообщения с таймером и одноразовые медиа не сохраняются. Удерживайте копию, чтобы удалить её. При отключении старые копии останутся, новые не появятся."),
        Section(title: "Оформление", rows: [
            .toggle("snow", "Снег в чатах", "snowflake", false),
            .toggle("usernames", "Значок NFT у имён", "at", true),
            .toggle("localNFT", "Локальные NFT в профиле", "diamond.fill", true)
        ], note: "Числовой ID в профиле копируется по нажатию. Локальную коллекцию видите только вы."),
        Section(title: "Войсченджер", rows: [
            .menu("voiceMessage", "Голосовые сообщения", "mic.fill", YuGramSettings.voices),
            .menu("voice", "Видеокружки", "waveform", YuGramSettings.voices)
        ], note: "Выберите эффект перед записью. Его услышит получатель. Чтобы послушать результат перед отправкой, приостановите запись и нажмите ▶. На звонки и диктовку эффект не влияет."),
        Section(title: "Видеокружки", rows: [
            .menu("mask", "Маска", "theatermasks.fill", [
                ("off", "Без маски"), ("pixel", "Пиксели"), ("blur", "Размытие"),
                ("clown", "Клоун"), ("question", "? и размытие")
            ]),
            .toggle("round60", "Кружки до 60 FPS", "speedometer", true)
        ], note: "Если камера не поддерживает 60 FPS, запись идёт в 30 FPS. С маской разрешение — 400 × 400. Проверьте маску перед отправкой."),
        Section(title: "Локальный баланс", rows: [.buy(.stars), .buy(.gram)],
                note: "Покупки бесплатны. В маркете подарков выберите «Локально». Этот баланс действует только в YuGram на этом устройстве."),
        Section(title: "Локальные NFT", rows: [.collection] + LocalCollection.catalog.indices.map { .gift($0) },
                note: "Выберите предмет и валюту для покупки. У предметов нет денежной стоимости, они не записываются в блокчейн."),
        Section(title: "Модерация YuGram", rows: [.device, .pair],
                note: "Для проверки блокировок сервер YuGram получает случайный ключ установки. При привязке бот свяжет устройство с вашим Telegram ID. Бейдж выдаётся через бота и делает роль и ID видимыми в YuGram.")
    ]

    init(
        account: Int64,
        keepDeletedMessages: Bool,
        setKeepDeletedMessages: @escaping (Bool) -> Void,
        removeDeletedMessages: @escaping () -> Void,
        artwork: YuGram.Artwork? = nil
    ) {
        self.account = account
        self.artwork = artwork
        self.keepDeletedMessages = keepDeletedMessages
        self.setKeepDeletedMessages = setKeepDeletedMessages
        self.removeDeletedMessages = removeDeletedMessages
        self.wallet = LocalCollection.load(account)
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = YuGram.title
        self.navigationItem.backButtonDisplayMode = .minimal
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(self.close))
        self.tableView.rowHeight = UITableView.automaticDimension
        self.tableView.estimatedRowHeight = 54
        let header = UIView(frame: CGRect(x: 0, y: 0, width: self.tableView.bounds.width, height: 88))
        let icon = UIImageView(image: YuGram.icon(size: 72))
        icon.center = CGPoint(x: header.bounds.midX, y: 44)
        icon.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin]
        header.addSubview(icon)
        self.tableView.tableHeaderView = header
        NotificationCenter.default.addObserver(self, selector: #selector(self.reloadStatus), name: YuGram.statusChanged, object: nil)
        DeviceModeration.shared.refresh()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        self.wallet = LocalCollection.load(self.account)
        self.tableView.reloadData()
    }

    @objc private func close() {
        self.dismiss(animated: true)
    }

    @objc private func reloadStatus() {
        self.tableView.reloadSections(IndexSet(integer: self.sections.count - 1), with: .none)
    }

    override func numberOfSections(in tableView: UITableView) -> Int { self.sections.count }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        self.sections[section].rows.count
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        self.sections[section].title
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        self.sections[section].note
    }

    private func toggle(title: String, isOn: Bool, changed: @escaping (Bool) -> Void) -> UISwitch {
        let control = UISwitch()
        control.accessibilityLabel = title
        control.isOn = isOn
        control.addAction(UIAction { [weak control] _ in
            guard let control else { return }
            changed(control.isOn)
        }, for: .valueChanged)
        return control
    }

    override func tableView(_ tableView: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        var content = cell.defaultContentConfiguration()
        content.textProperties.numberOfLines = 0
        content.secondaryTextProperties.color = .secondaryLabel
        content.imageProperties.reservedLayoutSize = CGSize(width: 28, height: 28)
        content.imageProperties.tintColor = .systemBlue
        let defaults = UserDefaults.standard
        switch self.sections[path.section].rows[path.row] {
        case let .toggle(key, title, image, initial):
            content.text = title
            content.image = UIImage(systemName: image)
            let isOn = defaults.object(forKey: "YuGram." + key) as? Bool ?? initial
            cell.accessoryView = self.toggle(title: title, isOn: isOn) { value in
                defaults.set(value, forKey: "YuGram." + key)
                NotificationCenter.default.post(name: YuGram.preferencesChanged, object: nil)
            }
            cell.selectionStyle = .none
        case .keepDeletedMessages:
            let title = "Сохранять удалённые"
            content.text = title
            content.image = UIImage(systemName: "archivebox.fill")
            cell.accessoryView = self.toggle(title: title, isOn: self.keepDeletedMessages) { [weak self] value in
                self?.keepDeletedMessages = value
                self?.setKeepDeletedMessages(value)
            }
            cell.selectionStyle = .none
        case .removeDeletedMessages:
            content.text = "Удалить все копии"
            content.textProperties.color = .systemRed
            content.image = UIImage(systemName: "trash")
            content.imageProperties.tintColor = .systemRed
            cell.accessibilityTraits.insert(.button)
        case let .menu(key, title, image, choices):
            let current = defaults.string(forKey: "YuGram." + key) ?? "off"
            content.text = title
            content.image = UIImage(systemName: image)
            content.secondaryText = choices.first { $0.0 == current }?.1 ?? choices.first?.1
            cell.accessoryType = .disclosureIndicator
        case let .buy(currency):
            let stars = currency == .stars
            content.text = stars ? "Звёзды" : "GRAM"
            content.secondaryText = self.wallet.balanceText(currency) + "  ·  Купить локально"
            content.image = UIImage(systemName: stars ? "star.fill" : "diamond.fill")
            content.imageProperties.tintColor = stars ? .systemOrange : .systemBlue
            cell.accessoryType = .disclosureIndicator
        case .collection:
            content.text = "Мои локальные NFT"
            content.secondaryText = self.wallet.summary.isEmpty ? "Открыть коллекцию" : self.wallet.summary
            content.image = UIImage(systemName: "square.grid.2x2.fill")
            cell.accessoryType = .disclosureIndicator
        case let .gift(index):
            let (symbol, name, cost) = LocalCollection.catalog[index]
            content.text = symbol + "   " + name
            if self.wallet.gifts.contains(index) {
                content.secondaryText = "В коллекции"
                cell.accessoryType = .checkmark
                cell.selectionStyle = .none
            } else {
                content.secondaryText = "\(cost) ★ или \(cost) GRAM"
                cell.accessoryType = .disclosureIndicator
            }
        case .device:
            content.text = "Код устройства"
            content.image = UIImage(systemName: "iphone")
            content.secondaryText = DeviceModeration.shared.status?.device ?? (DeviceModeration.shared.unavailable ? "Сервер недоступен · Повторить" : "Проверка…")
        case .pair:
            content.image = UIImage(systemName: "link")
            if let user = DeviceModeration.shared.status?.user_id {
                content.text = "Привязано · \(user)"
                content.secondaryText = "Обновить статус"
            } else {
                content.text = "Привязать через бота"
                content.secondaryText = DeviceModeration.shared.status?.bot_username.map { "@" + $0 } ?? "Получить одноразовый код"
            }
            cell.accessoryType = .disclosureIndicator
        }
        cell.contentConfiguration = content
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt path: IndexPath) {
        tableView.deselectRow(at: path, animated: true)
        let choices = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        choices.popoverPresentationController?.sourceView = tableView
        choices.popoverPresentationController?.sourceRect = tableView.rectForRow(at: path)
        switch self.sections[path.section].rows[path.row] {
        case .toggle, .keepDeletedMessages:
            if let control = tableView.cellForRow(at: path)?.accessoryView as? UISwitch {
                control.setOn(!control.isOn, animated: true)
                control.sendActions(for: .valueChanged)
            }
            return
        case .removeDeletedMessages:
            choices.title = "Удалить все копии?"
            choices.message = "Копии удалённых сообщений исчезнут из всех чатов этого аккаунта на устройстве. Отменить это действие нельзя."
            choices.addAction(UIAlertAction(title: "Удалить все копии", style: .destructive) { [weak self] _ in
                self?.removeDeletedMessages()
            })
        case let .menu(key, title, _, values):
            if key == "voiceMessage" || key == "voice" {
                let picker = YuGramVoicePicker(title: title, key: "YuGram." + key, effects: values)
                self.navigationController?.pushViewController(picker, animated: true)
                return
            }
            choices.title = title
            for (id, name) in values {
                choices.addAction(UIAlertAction(title: name, style: .default) { [weak self] _ in
                    UserDefaults.standard.set(id, forKey: "YuGram." + key)
                    self?.tableView.reloadData()
                })
            }
        case let .buy(currency):
            choices.title = "Купить локально · \(currency.rawValue)"
            choices.message = "Бесплатно, только на этом устройстве."
            for amount in [100, 500, 1000, 5000, 100000, 1000000] {
                choices.addAction(UIAlertAction(title: "+\(amount)", style: .default) { [weak self] _ in
                    guard let self else { return }
                    if self.wallet.buy(currency, amount: amount) { self.save() }
                    else { self.alert("Достигнут лимит баланса") }
                })
            }
        case .collection:
            self.navigationController?.pushViewController(LocalGallery(account: self.account, artwork: self.artwork), animated: true)
            return
        case let .gift(index):
            guard !self.wallet.gifts.contains(index) else { return }
            let (symbol, name, cost) = LocalCollection.catalog[index]
            choices.title = symbol + "  " + name
            choices.message = "Локальная покупка"
            for currency in [LocalCollection.Currency.stars, .gram] {
                choices.addAction(UIAlertAction(title: "Купить за \(cost) \(currency.rawValue)", style: .default) { [weak self] _ in
                    guard let self else { return }
                    if self.wallet.unlock(index, using: currency) { self.save() }
                    else { self.alert("Пополните локальный баланс") }
                })
            }
        case .device:
            if let device = DeviceModeration.shared.status?.device {
                YuGram.copyID(device)
                self.alert("Код устройства скопирован")
            } else {
                DeviceModeration.shared.refresh()
            }
            return
        case .pair:
            if DeviceModeration.shared.status?.user_id != nil {
                DeviceModeration.shared.refresh()
            } else {
                DeviceModeration.shared.pair { [weak self] status in
                    guard let self else { return }
                    guard let code = status?.pair_code, let username = status?.bot_username else {
                        self.alert("Бот пока недоступен. Попробуйте ещё раз.")
                        return
                    }
                    let command = "/pair " + code
                    let dialog = UIAlertController(title: command, message: "Отправьте эту команду @\(username) в личном чате в течение 5 минут. Не передавайте код другим людям.", preferredStyle: .alert)
                    dialog.addAction(UIAlertAction(title: "Скопировать команду", style: .default) { _ in
                        UIPasteboard.general.setItems([["public.utf8-plain-text": command]], options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(300)])
                    })
                    dialog.addAction(UIAlertAction(title: "Отмена", style: .cancel))
                    self.present(dialog, animated: true)
                }
            }
            return
        }
        choices.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        self.present(choices, animated: true)
    }

    private func save() {
        self.wallet.save(self.account)
        NotificationCenter.default.post(name: YuGram.preferencesChanged, object: nil)
        self.tableView.reloadData()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func alert(_ text: String) {
        let alert = UIAlertController(title: text, message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        self.present(alert, animated: true)
    }
}

private final class YuGramVoicePicker: UITableViewController {
    private let key: String
    private let effects: [(String, String)]
    private let selected: Int

    init(title: String, key: String, effects: [(String, String)]) {
        self.key = key
        self.effects = effects
        let current = UserDefaults.standard.string(forKey: key) ?? "off"
        self.selected = effects.firstIndex(where: { $0.0 == current }) ?? 0
        super.init(style: .insetGrouped)
        self.title = title
    }

    required init?(coder: NSCoder) { return nil }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        self.effects.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        var content = cell.defaultContentConfiguration()
        content.text = self.effects[path.row].1
        content.textProperties.numberOfLines = 0
        cell.contentConfiguration = content
        cell.accessibilityTraits.insert(.button)
        if path.row == self.selected {
            cell.accessoryType = .checkmark
            cell.accessibilityTraits.insert(.selected)
        }
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt path: IndexPath) {
        UserDefaults.standard.set(self.effects[path.row].0, forKey: self.key)
        self.navigationController?.popViewController(animated: true)
    }
}
