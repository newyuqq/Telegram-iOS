import UIKit

final class YuGramSettings: UITableViewController {
    private enum Row {
        case toggle(String, String, String, Bool)
        case menu(String, String, String, [(String, String)])
        case buy(LocalCollection.Currency)
        case gift(Int)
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
        ("robot", "Робот"), ("echo", "Эхо"), ("radio", "Рация")
    ]

    private let account: Int64
    private var wallet: LocalCollection
    private let sections = [
        Section(title: "Приватность", rows: [
            .toggle("ghost", "Режим призрака", "eye.slash.fill", false)
        ], note: "Скрывает набор текста, запись и автоматические отметки о прочтении в чатах. Активность в других клиентах и отправленные сообщения могут выдать ваш онлайн."),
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
            ])
        ], note: "Эффект попадёт в запись. С масками видео записывается в 400 × 400. Распознавание лица может ошибаться."),
        Section(title: "Локальный баланс", rows: [.buy(.stars), .buy(.gram)],
                note: "Покупки бесплатны. Баланс хранится только на этом устройстве и не используется для платежей в Telegram."),
        Section(title: "Локальные NFT", rows: LocalCollection.catalog.indices.map { .gift($0) },
                note: "Выберите предмет и валюту для покупки. У предметов нет денежной стоимости, они не записываются в блокчейн."),
        Section(title: "Модерация YuGram", rows: [.device, .pair],
                note: "Для проверки блокировок сервер YuGram получает случайный ключ установки. При привязке бот свяжет устройство с вашим Telegram ID. Бейдж выдаётся через бота и делает роль и ID видимыми в YuGram.")
    ]

    init(account: Int64) {
        self.account = account
        self.wallet = LocalCollection.load(account)
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = YuGram.title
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
            let control = UISwitch()
            control.accessibilityLabel = title
            control.isOn = defaults.object(forKey: "YuGram." + key) as? Bool ?? initial
            control.addAction(UIAction { [weak control] _ in
                guard let control else { return }
                defaults.set(control.isOn, forKey: "YuGram." + key)
                NotificationCenter.default.post(name: YuGram.preferencesChanged, object: nil)
            }, for: .valueChanged)
            cell.accessoryView = control
            cell.selectionStyle = .none
        case let .menu(key, title, image, choices):
            let current = defaults.string(forKey: "YuGram." + key) ?? "off"
            content.text = title
            content.image = UIImage(systemName: image)
            content.secondaryText = choices.first { $0.0 == current }?.1
            cell.accessoryType = .disclosureIndicator
        case let .buy(currency):
            let stars = currency == .stars
            content.text = stars ? "Звёзды" : "GRAM"
            content.secondaryText = String(stars ? self.wallet.stars : self.wallet.gram) + "  ·  Купить локально"
            content.image = UIImage(systemName: stars ? "star.fill" : "diamond.fill")
            content.imageProperties.tintColor = stars ? .systemOrange : .systemBlue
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
        case .toggle:
            if let control = tableView.cellForRow(at: path)?.accessoryView as? UISwitch {
                control.setOn(!control.isOn, animated: true)
                control.sendActions(for: .valueChanged)
            }
            return
        case let .menu(key, title, _, values):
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
            for amount in [100, 500, 1000, 5000] {
                choices.addAction(UIAlertAction(title: "+\(amount)", style: .default) { [weak self] _ in
                    guard let self else { return }
                    if self.wallet.buy(currency, amount: amount) { self.save() }
                    else { self.alert("Достигнут лимит баланса") }
                })
            }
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
        self.tableView.reloadData()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func alert(_ text: String) {
        let alert = UIAlertController(title: text, message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        self.present(alert, animated: true)
    }
}
