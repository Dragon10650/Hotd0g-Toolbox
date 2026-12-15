import UIKit

private func makeStyledTextView(text: String) -> UITextView {
    let tv = UITextView()
    tv.backgroundColor = ToolboxTheme.cardSurface
    tv.textColor = ToolboxTheme.textPrimary
    tv.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
    tv.isEditable = false
    tv.layer.cornerRadius = 10
    tv.textContainerInset = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
    tv.text = text
    tv.translatesAutoresizingMaskIntoConstraints = false
    return tv
}

private func attachSingleTextView(_ textView: UITextView, to view: UIView) {
    view.backgroundColor = ToolboxTheme.background
    view.overrideUserInterfaceStyle = .dark
    view.addSubview(textView)
    NSLayoutConstraint.activate([
        textView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
        textView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
        textView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
        textView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12)
    ])
}

final class CompatibilityDetailViewController: UIViewController {
    private var pathField: UITextField?
    private var textView: UITextView?
    private var logLines: [String] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Совместимость Hotd0g"
        view.backgroundColor = .black

        let field = UITextField()
        field.translatesAutoresizingMaskIntoConstraints = false
        field.borderStyle = .roundedRect
        field.backgroundColor = UIColor(white: 0.14, alpha: 1)
        field.textColor = .white
        field.tintColor = .systemGreen
        field.placeholder = "/private/var/mobile/Library или fid=<inode>"
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.returnKeyType = .done
        field.delegate = self
        self.pathField = field

        let btnStatus = makeActionButton(title: "status", action: #selector(onStatus))
        let btnGrant = makeActionButton(title: "grant", action: #selector(onGrant))
        let btnFid = makeActionButton(title: "fid", action: #selector(onFidGrant))
        let btnPhotos = makeActionButton(title: "photos", action: #selector(onPhotosGrant))
        let btnList = makeActionButton(title: "list", action: #selector(onList))
        let btnRead = makeActionButton(title: "read", action: #selector(onRead))

        let row1 = UIStackView(arrangedSubviews: [btnStatus, btnGrant, btnFid])
        row1.axis = .horizontal
        row1.distribution = .fillEqually
        row1.spacing = 8

        let row2 = UIStackView(arrangedSubviews: [btnPhotos, btnList, btnRead])
        row2.axis = .horizontal
        row2.distribution = .fillEqually
        row2.spacing = 8

        let controlsStack = UIStackView(arrangedSubviews: [field, row1, row2])
        controlsStack.translatesAutoresizingMaskIntoConstraints = false
        controlsStack.axis = .vertical
        controlsStack.spacing = 8

        let tv = makeStyledTextView(text: "")
        tv.translatesAutoresizingMaskIntoConstraints = false
        self.textView = tv

        view.addSubview(controlsStack)
        view.addSubview(tv)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            controlsStack.topAnchor.constraint(equalTo: guide.topAnchor, constant: 12),
            controlsStack.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 12),
            controlsStack.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -12),
            field.heightAnchor.constraint(equalToConstant: 38),

            tv.topAnchor.constraint(equalTo: controlsStack.bottomAnchor, constant: 10),
            tv.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 12),
            tv.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -12),
            tv.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -12)
        ])

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "hd_connect",
            style: .plain,
            target: self,
            action: #selector(runConnectCheck)
        )

        Hotd0gEngine.shared.configureLogger { [weak self] line in
            guard let self = self else { return }
            self.appendLog("[LOG] \(line)")
        }

        renderReport(connectInfo: nil, identityInfo: nil)
    }

    private func makeActionButton(title: String, action: Selector) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setTitle(title, for: .normal)
        btn.setTitleColor(.white, for: .normal)
        btn.backgroundColor = UIColor(white: 0.2, alpha: 1)
        btn.layer.cornerRadius = 8
        btn.heightAnchor.constraint(equalToConstant: 36).isActive = true
        btn.addTarget(self, action: action, for: .touchUpInside)
        return btn
    }

    private func currentTarget() -> String {
        let raw = (pathField?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? "/private/var/mobile/Library" : raw
    }

    private func appendLog(_ entry: String) {
        logLines.append(entry)
        if logLines.count > 80 {
            logLines.removeFirst(logLines.count - 80)
        }
        renderReport(connectInfo: lastConnectInfo, identityInfo: lastIdentityInfo)
    }

    private var lastConnectInfo: [String: Any]?
    private var lastIdentityInfo: [String: Any]?

    @objc private func runConnectCheck() {
        view.endEditing(true)
        let conn = Hotd0gEngine.shared.connectHotd0g()
        let ident = Hotd0gEngine.shared.fetchIdentity()
        lastConnectInfo = conn
        lastIdentityInfo = ident
        appendLog("hd_connect -> \(conn)")
        appendLog("hd_identity -> \(ident)")
    }

    @objc private func onStatus() {
        view.endEditing(true)
        let target = currentTarget()
        let res = Hotd0gEngine.shared.inspectPath(target)
        appendLog("hd_status(\(target)) -> \(res)")
    }

    @objc private func onGrant() {
        view.endEditing(true)
        let target = currentTarget()
        let res = Hotd0gEngine.shared.grantAccess(path: target, route: .bookmark)
        appendLog("hd_grant(\(target)) -> \(res)")
    }

    @objc private func onFidGrant() {
        view.endEditing(true)
        let target = currentTarget()
        let res = Hotd0gEngine.shared.grantAccess(path: target, route: .fileID)
        appendLog("hd_fid_grant(\(target)) -> \(res)")
    }

    @objc private func onPhotosGrant() {
        view.endEditing(true)
        let target = currentTarget()
        let res = Hotd0gEngine.shared.grantAccess(path: target, route: .photosProvider)
        appendLog("hd_photos_grant(\(target)) -> \(res)")
    }

    @objc private func onList() {
        view.endEditing(true)
        let target = currentTarget()
        let res = Hotd0gEngine.shared.listHotd0gPath(target)
        appendLog("hd_list(\(target)) -> \(res)")
    }

    @objc private func onRead() {
        view.endEditing(true)
        let target = currentTarget()
        let res = Hotd0gEngine.shared.readHotd0gFile(target, offset: 0, maxBytes: 512)
        appendLog("hd_read(\(target)) -> \(res)")
    }

    private func renderReport(connectInfo: [String: Any]?, identityInfo: [String: Any]?) {
        let report = Hotd0gEngine.shared.generateCompatibilityReport()
        let dirsText = report.directories.map { d in
            "• \(d.title) [R:\(d.canRead ? "OK" : "NO") / W:\(d.canWrite ? "OK" : "NO")]\n  \(d.path)"
        }.joined(separator: "\n")
        let warnsText = report.warnings.map { "⚠ \($0)" }.joined(separator: "\n")
        let historyText = logLines.isEmpty ? "Действия ещё не вызывались" : logLines.joined(separator: "\n")

        let connText = connectInfo.map { "\($0)" } ?? "Нажмите «hd_connect» в правом верхнем углу"
        let identText = identityInfo.map { "\($0)" } ?? "Не запрашивалось"

        textView?.text = """
        ОС: \(report.osVersion) | \(report.architecture) | \(report.deviceModel)
        Статус движка: \(Hotd0gEngine.shared.lastInitializationMessage)

        hd_connect():
        \(connText)

        hd_identity():
        \(identText)

        Журнал вызовов:
        \(historyText)

        Директории:
        \(dirsText)

        Ограничения и предупреждения:
        \(warnsText)
        """
    }
}

extension CompatibilityDetailViewController: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}

final class TendiesManagerViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Tendies Manager"
        let body = """
        Модуль работы с пакетами .tendies для PosterBoard.

        • Импорт и проверка целостности (SHA-256) выполняются в локальном хранилище приложения.
        • Прямая запись в системные каталоги PosterBoard и принудительная активация без системных привилегий могут быть недоступны на текущей версии iOS.
        """
        attachSingleTextView(makeStyledTextView(text: body), to: view)
    }
}

final class MobileGestaltEditorViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "MobileGestalt Editor"
        let entries = MobileGestaltService.shared.defaultEntries()
        let list = entries.map { "• \($0.key) (\($0.category)): \($0.valueDescription)" }.joined(separator: "\n")
        let body = """
        Доступные записи конфигурации:
        \(list)

        Примечание: изменение параметров MobileGestalt не гарантирует включение аппаратных функций без поддержки прошивки и системных сервисов.
        """
        attachSingleTextView(makeStyledTextView(text: body), to: view)
    }
}

final class PasscodeCustomizerViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Passcode Customizer"
        let presets = PasscodeService.shared.catalogPresets()
        let list = presets.map { "• \($0.name) — акцент \($0.accentHex), шрифт \($0.fontName)" }.joined(separator: "\n")
        let body = """
        Каталог тем и пресетов:
        \(list)

        Ограничения: приложение не перехватывает пароль, не изменяет Secure Enclave и не обходит Face ID / Touch ID.
        """
        attachSingleTextView(makeStyledTextView(text: body), to: view)
    }
}

final class PreferencesEditorViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Preferences Editor"
        let body = """
        Редактор Property List (.plist) в разрешённых директориях.

        • Каждая запись проверяется на доступность пути и создаёт резервную копию с проверкой целостности.
        • Защищённые системные директории блокируются.
        """
        attachSingleTextView(makeStyledTextView(text: body), to: view)
    }
}

final class FileManagerBrowserViewController: UIViewController {
    private let initialPath: String

    init(initialPath: String) {
        self.initialPath = initialPath
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "File Manager"
        let entries = (try? FileSystemService.shared.listDirectory(at: initialPath)) ?? []
        let lines = entries.map { e in
            let kind = e.isDirectory ? "[DIR]" : "[FILE]"
            return "\(kind) \(e.name) (\(e.size) B)"
        }
        let body = """
        Каталог: \(initialPath)
        Элементов: \(entries.count)

        \(lines.isEmpty ? "Каталог пуст или недоступен." : lines.joined(separator: "\n"))
        """
        attachSingleTextView(makeStyledTextView(text: body), to: view)
    }
    private struct Hotd0gEntryItem {
    let name: String
    let path: String
    let isDir: Bool
    let size: Int64
    let modeString: String
    let readable: Bool
    let writable: Bool
}

final class FileManagerBrowserViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let currentPath: String
    private var entries: [Hotd0gEntryItem] = []
    private var statusBannerText: String = "Загрузка..."

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let statusLabel = UILabel()

    init(initialPath: String = "/private/var/mobile/Media/DCIM") {
        self.currentPath = initialPath
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        self.currentPath = "/private/var/mobile/Media/DCIM"
        super.init(coder: coder)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = (currentPath as NSString).lastPathComponent.isEmpty ? currentPath : (currentPath as NSString).lastPathComponent
        view.backgroundColor = .black

        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(barButtonSystemItem: .refresh, target: self, action: #selector(onRefreshTapped)),
            UIBarButtonItem(title: "Путь", style: .plain, target: self, action: #selector(onChangePathTapped))
        ]

        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
        statusLabel.textColor = .systemGreen
        statusLabel.backgroundColor = UIColor(white: 0.1, alpha: 1)
        statusLabel.numberOfLines = 2
        statusLabel.textAlignment = .left

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = .black
        tableView.separatorColor = UIColor(white: 0.2, alpha: 1)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "EntryCell")

        view.addSubview(statusLabel)
        view.addSubview(tableView)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            statusLabel.topAnchor.constraint(equalTo: guide.topAnchor, constant: 6),
            statusLabel.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 12),
            statusLabel.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -12),

            tableView.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 6),
            tableView.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: guide.bottomAnchor)
        ])

        reloadDirectory(attemptAutoGrant: true)
    }

    @objc private func onRefreshTapped() {
        reloadDirectory(attemptAutoGrant: true)
    }

    @objc private func onChangePathTapped() {
        let alert = UIAlertController(title: "Открыть путь", message: currentPath, preferredStyle: .alert)
        alert.addTextField { tf in
            tf.text = self.currentPath
            tf.autocapitalizationType = .none
            tf.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Открыть", style: .default) { [weak self] _ in
            guard let self = self,
                  let text = alert.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty else { return }
            let nextVC = FileManagerBrowserViewController(initialPath: text)
            self.navigationController?.pushViewController(nextVC, animated: true)
        })
        present(alert, animated: true)
    }

    private func reloadDirectory(attemptAutoGrant: Bool) {
        let st = Hotd0gEngine.shared.inspectPath(currentPath)
        let listable = (st["listable"] as? NSNumber)?.intValue ?? 0
        let readable = (st["readable"] as? NSNumber)?.intValue ?? 0

        if attemptAutoGrant && (listable == 0 || readable == 0) {
            if currentPath.hasPrefix("/private/var/mobile/Media") || currentPath.hasPrefix("/var/mobile/Media") {
                _ = Hotd0gEngine.shared.grantAccess(path: currentPath, route: .photosProvider)
            } else if currentPath.contains("Mobile Documents") {
                _ = Hotd0gEngine.shared.grantAccess(path: currentPath, route: .bookmark)
            }
        }

        let res = Hotd0gEngine.shared.listHotd0gPath(currentPath)
        let ok = (res["ok"] as? NSNumber)?.intValue ?? 0
        let errnoVal = (res["errnoValue"] as? NSNumber)?.intValue ?? 0
        let rawEntries = res["entries"] as? [[String: Any]] ?? []

        let parsed: [Hotd0gEntryItem] = rawEntries.compactMap { dict in
            let name = (dict["name"] as? String) ?? ""
            let path: String
            if let p = dict["path"] as? String, !p.isEmpty {
                path = p
            } else if !name.isEmpty {
                path = (currentPath as NSString).appendingPathComponent(name)
            } else {
                return nil
            }
            let displayName = name.isEmpty ? ((path as NSString).lastPathComponent) : name
            let isDir = ((dict["isDir"] as? NSNumber)?.intValue ?? 0) != 0
            let size = (dict["size"] as? NSNumber)?.int64Value ?? 0
            let modeStr = (dict["modeString"] as? String) ?? (isDir ? "dir" : "file")
            let r = ((dict["readable"] as? NSNumber)?.intValue ?? 1) != 0
            let w = ((dict["writable"] as? NSNumber)?.intValue ?? 0) != 0
            return Hotd0gEntryItem(
                name: displayName,
                path: path,
                isDir: isDir,
                size: size,
                modeString: modeStr,
                readable: r,
                writable: w
            )
        }

        entries = parsed.sorted { lhs, rhs in
            if lhs.isDir != rhs.isDir { return lhs.isDir && !rhs.isDir }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }

        if ok == 1 {
            statusBannerText = "hd_list ok=1 | \(entries.count) эл. | \(currentPath)"
            statusLabel.textColor = .systemGreen
        } else {
            let errText = (res["error"] as? String) ?? "errno=\(errnoVal)"
            statusBannerText = "hd_list ok=0 (\(errText)) | \(currentPath)"
            statusLabel.textColor = .systemOrange
        }
        statusLabel.text = statusBannerText
        tableView.reloadData()
    }

    private func previewFile(_ item: Hotd0gEntryItem) {
        let res = Hotd0gEngine.shared.readHotd0gFile(item.path, offset: 0, maxBytes: 4096)
        let ok = (res["ok"] as? NSNumber)?.intValue ?? 0
        let errnoVal = (res["errnoValue"] as? NSNumber)?.intValue ?? 0
        let totalSize = (res["size"] as? NSNumber)?.int64Value ?? item.size

        let previewBody: String
        if ok == 1 {
            if let data = res["data"] as? Data {
                if let utf8 = String(data: data, encoding: .utf8),
                   !utf8.contains("\0") {
                    previewBody = utf8
                } else {
                    let prefixBytes = data.prefix(256).map { String(format: "%02x", $0) }.joined(separator: " ")
                    let ascii = String(bytes: data.prefix(256).map { ($0 >= 32 && $0 < 127) ? $0 : 46 }, encoding: .ascii) ?? ""
                    previewBody = "Размер: \(totalSize) Б (прочитано \(data.count) Б)\nASCII: \(ascii)\nHEX: \(prefixBytes)"
                }
            } else if let str = res["data"] as? String {
                previewBody = str
            } else {
                previewBody = "\(res)"
            }
        } else {
            let err = (res["error"] as? String) ?? "errno=\(errnoVal)"
            previewBody = "Ошибка чтения hd_read: \(err)\nОтвет: \(res)"
        }

        let alert = UIAlertController(
            title: item.name,
            message: String(previewBody.prefix(1500)),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Закрыть", style: .cancel))
        present(alert, animated: true)
    }

    // MARK: - UITableViewDataSource

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        entries.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "EntryCell", for: indexPath)
        let item = entries[indexPath.row]
        var config = cell.defaultContentConfiguration()
        let prefix = item.isDir ? "[DIR] " : "[FILE] "
        config.text = prefix + item.name
        config.textProperties.color = item.isDir ? .systemCyan : .white
        config.textProperties.font = .monospacedSystemFont(ofSize: 14, weight: item.isDir ? .semibold : .regular)

        let rwTag = "R:\(item.readable ? "1" : "0")/W:\(item.writable ? "1" : "0")"
        config.secondaryText = "\(item.modeString) • \(item.size) Б • \(rwTag)"
        config.secondaryTextProperties.color = .lightGray
        config.secondaryTextProperties.font = .monospacedSystemFont(ofSize: 11, weight: .regular)

        cell.contentConfiguration = config
        cell.backgroundColor = .black
        cell.accessoryType = item.isDir ? .disclosureIndicator : .none
        return cell
    }

    // MARK: - UITableViewDelegate

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let item = entries[indexPath.row]
        if item.isDir {
            let childVC = FileManagerBrowserViewController(initialPath: item.path)
            navigationController?.pushViewController(childVC, animated: true)
        } else {
            previewFile(item)
        }
    }
}
}

final class AppDataManagerViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "App Data Manager"
        let containers = AppDataService.shared.discoverContainers()
        let lines = containers.map { c in
            "• \(c.name) [доступ: \(c.isAccessible ? "да" : "нет")]\n  \(c.rootPath)"
        }.joined(separator: "\n")
        let body = """
        Обнаруженные контейнеры:
        \(lines)

        Keychain и базы TCC недоступны.
        """
        attachSingleTextView(makeStyledTextView(text: body), to: view)
    }
}

final class BackupRestoreViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Backup & Restore"
        let backups = BackupService.shared.listBackups()
        let lines = backups.map { b in
            "• \(b.label) — файлов: \(b.items.count)"
        }
        let body = """
        Сохранено резервных копий: \(backups.count)

        \(lines.isEmpty ? "Резервных копий пока нет." : lines.joined(separator: "\n"))
        """
        attachSingleTextView(makeStyledTextView(text: body), to: view)
    }
}

final class ToolboxSettingsViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Settings"
        let engine = Hotd0gEngine.shared
        let body = """
        Hotd0g Toolbox
        Версия ОС: \(engine.osVersionString)
        Архитектура: \(engine.architectureName)
        Состояние движка: \(engine.lastInitializationMessage)
        """
        attachSingleTextView(makeStyledTextView(text: body), to: view)
    }
}
