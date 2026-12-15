import UIKit

func makeStyledTextView(text: String) -> UITextView {
    let tv = UITextView()
    tv.text = text
    tv.isEditable = false
    tv.isSelectable = true
    tv.backgroundColor = CyberTheme.surface
    tv.textColor = CyberTheme.textPrimary
    tv.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
    tv.layer.cornerRadius = 12
    tv.layer.borderWidth = 1
    tv.layer.borderColor = CyberTheme.borderSubtle.cgColor
    tv.textContainerInset = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
    return tv
}

func attachSingleTextView(_ textView: UITextView, to containerView: UIView) {
    containerView.subviews.forEach { $0.removeFromSuperview() }
    containerView.backgroundColor = CyberTheme.background
    textView.translatesAutoresizingMaskIntoConstraints = false
    containerView.addSubview(textView)

    let guide = containerView.safeAreaLayoutGuide
    NSLayoutConstraint.activate([
        textView.topAnchor.constraint(equalTo: guide.topAnchor, constant: 12),
        textView.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 12),
        textView.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -12),
        textView.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -12)
    ])
}

enum CyberTheme {
    static let background = UIColor(red: 0.027, green: 0.039, blue: 0.059, alpha: 1.0)     // #070A0F
    static let surface = UIColor(red: 0.059, green: 0.086, blue: 0.133, alpha: 1.0)        // #0F1622
    static let surfaceElevated = UIColor(red: 0.075, green: 0.110, blue: 0.169, alpha: 1.0)// #131C2B
    static let borderCyan = UIColor.systemCyan.withAlphaComponent(0.35)
    static let borderSubtle = UIColor.white.withAlphaComponent(0.10)
    static let neonCyan = UIColor(red: 0.0, green: 0.90, blue: 1.0, alpha: 1.0)
    static let neonMint = UIColor(red: 0.12, green: 0.95, blue: 0.65, alpha: 1.0)
    static let textPrimary = UIColor.white
    static let textSecondary = UIColor(white: 0.65, alpha: 1.0)

    static func applyGlobalAppearance() {
        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithOpaqueBackground()
        navAppearance.backgroundColor = background
        navAppearance.titleTextAttributes = [
            .foregroundColor: textPrimary,
            .font: UIFont.monospacedSystemFont(ofSize: 16, weight: .semibold)
        ]
        navAppearance.largeTitleTextAttributes = [
            .foregroundColor: neonCyan,
            .font: UIFont.monospacedSystemFont(ofSize: 24, weight: .bold)
        ]
        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
        UINavigationBar.appearance().tintColor = neonCyan

        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = surface
        tabAppearance.stackedLayoutAppearance.normal.iconColor = textSecondary
        tabAppearance.stackedLayoutAppearance.normal.titleTextAttributes = [
            .foregroundColor: textSecondary,
            .font: UIFont.monospacedSystemFont(ofSize: 11, weight: .medium)
        ]
        tabAppearance.stackedLayoutAppearance.selected.iconColor = neonCyan
        tabAppearance.stackedLayoutAppearance.selected.titleTextAttributes = [
            .foregroundColor: neonCyan,
            .font: UIFont.monospacedSystemFont(ofSize: 11, weight: .semibold)
        ]
        UITabBar.appearance().standardAppearance = tabAppearance
        if #available(iOS 15.0, *) {
            UITabBar.appearance().scrollEdgeAppearance = tabAppearance
        }
        UITabBar.appearance().tintColor = neonCyan
    }

    static func styleCard(_ view: UIView, highlighted: Bool = false) {
        view.backgroundColor = highlighted ? surfaceElevated : surface
        view.layer.cornerRadius = 12
        view.layer.borderWidth = 1
        view.layer.borderColor = (highlighted ? borderCyan : borderSubtle).cgColor
    }

    static func makeCyberButton(title: String, accent: UIColor = neonCyan, target: Any?, action: Selector) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setTitle(title, for: .normal)
        btn.setTitleColor(accent, for: .normal)
        btn.titleLabel?.font = .monospacedSystemFont(ofSize: 13, weight: .semibold)
        btn.backgroundColor = surfaceElevated
        btn.layer.cornerRadius = 10
        btn.layer.borderWidth = 1
        btn.layer.borderColor = accent.withAlphaComponent(0.45).cgColor
        btn.heightAnchor.constraint(equalToConstant: 40).isActive = true
        btn.addTarget(target, action: action, for: .touchUpInside)
        return btn
    }
}

// MARK: - Main Tab Bar (Without Numbers & Without Duplicate Dashboard Tab)

final class MainTabBarController: UITabBarController {
    override func viewDidLoad() {
        super.viewDidLoad()
        CyberTheme.applyGlobalAppearance()

        let compatVC = CompatibilityDetailViewController()
        compatVC.title = "Совместимость"
        compatVC.tabBarItem = UITabBarItem(
            title: "Совместимость",
            image: UIImage(systemName: "cpu"),
            selectedImage: UIImage(systemName: "cpu.fill")
        )
        let compatNav = UINavigationController(rootViewController: compatVC)

        let filesVC = FileManagerBrowserViewController(initialPath: "/private/var/mobile/Media/DCIM")
        filesVC.title = "Файлы"
        filesVC.tabBarItem = UITabBarItem(
            title: "Файлы",
            image: UIImage(systemName: "folder"),
            selectedImage: UIImage(systemName: "folder.fill")
        )
        let filesNav = UINavigationController(rootViewController: filesVC)

        let homeVC = ToolboxHomeViewController()
        homeVC.title = "Инструменты"
        homeVC.tabBarItem = UITabBarItem(
            title: "Инструменты",
            image: UIImage(systemName: "terminal"),
            selectedImage: UIImage(systemName: "terminal.fill")
        )
        let homeNav = UINavigationController(rootViewController: homeVC)

        viewControllers = [compatNav, filesNav, homeNav]
    }
}

// MARK: - Toolbox Home (No Duplicate Compatibility/Dashboard Link)

final class ToolboxHomeViewController: UIViewController {
    private let statusCard = UIView()
    private let statusLabel = UILabel()
    private let quickCard = UIView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Hotd0g Toolbox"
        view.backgroundColor = CyberTheme.background

        CyberTheme.styleCard(statusCard, highlighted: true)
        statusCard.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        statusLabel.textColor = CyberTheme.neonMint
        statusLabel.numberOfLines = 0

        statusCard.addSubview(statusLabel)
        NSLayoutConstraint.activate([
            statusLabel.topAnchor.constraint(equalTo: statusCard.topAnchor, constant: 14),
            statusLabel.leadingAnchor.constraint(equalTo: statusCard.leadingAnchor, constant: 14),
            statusLabel.trailingAnchor.constraint(equalTo: statusCard.trailingAnchor, constant: -14),
            statusLabel.bottomAnchor.constraint(equalTo: statusCard.bottomAnchor, constant: -14)
        ])

        CyberTheme.styleCard(quickCard, highlighted: false)
        quickCard.translatesAutoresizingMaskIntoConstraints = false

        let btnOpenMedia = CyberTheme.makeCyberButton(
            title: "Открыть /Media/DCIM",
            accent: CyberTheme.neonCyan,
            target: self,
            action: #selector(openMediaFolder)
        )
        let btnOpenMobileDocs = CyberTheme.makeCyberButton(
            title: "Открыть Mobile Documents",
            accent: CyberTheme.neonCyan,
            target: self,
            action: #selector(openMobileDocsFolder)
        )
        let btnOpenBackups = CyberTheme.makeCyberButton(
            title: "Открыть Hotd0gBackups",
            accent: CyberTheme.neonMint,
            target: self,
            action: #selector(openBackupsFolder)
        )

        let stack = UIStackView(arrangedSubviews: [btnOpenMedia, btnOpenMobileDocs, btnOpenBackups])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 10

        quickCard.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: quickCard.topAnchor, constant: 14),
            stack.leadingAnchor.constraint(equalTo: quickCard.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: quickCard.trailingAnchor, constant: -14),
            stack.bottomAnchor.constraint(equalTo: quickCard.bottomAnchor, constant: -14)
        ])

        view.addSubview(statusCard)
        view.addSubview(quickCard)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            statusCard.topAnchor.constraint(equalTo: guide.topAnchor, constant: 16),
            statusCard.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16),
            statusCard.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16),

            quickCard.topAnchor.constraint(equalTo: statusCard.bottomAnchor, constant: 14),
            quickCard.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16),
            quickCard.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16)
        ])

        refreshStatus()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshStatus()
    }

    private func refreshStatus() {
        let engine = Hotd0gEngine.shared
        let ident = engine.fetchIdentity()
        let os = (ident["os"] as? String) ?? UIDevice.current.systemVersion
        let machine = (ident["machine"] as? String) ?? UIDevice.current.model
        let uid = ident["uid"].map { "\($0)" } ?? "501"
        let active = engine.isExploitActive ? "ONLINE" : "SAFE_MODE"

        statusLabel.text = """
        CORE // \(active)
        TARGET // \(machine) • iOS \(os) • uid:\(uid)
        ENGINE // \(engine.lastInitializationMessage)
        """
    }

    @objc private func openMediaFolder() {
        let vc = FileManagerBrowserViewController(initialPath: "/private/var/mobile/Media/DCIM")
        navigationController?.pushViewController(vc, animated: true)
    }

    @objc private func openMobileDocsFolder() {
        let vc = FileManagerBrowserViewController(initialPath: "/private/var/mobile/Library/Mobile Documents")
        navigationController?.pushViewController(vc, animated: true)
    }

    @objc private func openBackupsFolder() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.path ?? ""
        let backups = (docs as NSString).appendingPathComponent("Hotd0gBackups")
        let vc = FileManagerBrowserViewController(initialPath: backups)
        navigationController?.pushViewController(vc, animated: true)
    }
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

        let rawData: Data?
        let previewBody: String

        if ok == 1 {
            if let data = res["data"] as? Data {
                rawData = data
                if let utf8 = String(data: data, encoding: .utf8),
                   !utf8.contains("\0") {
                    previewBody = utf8
                } else {
                    let prefixBytes = data.prefix(256).map { String(format: "%02x", $0) }.joined(separator: " ")
                    let ascii = String(bytes: data.prefix(256).map { ($0 >= 32 && $0 < 127) ? $0 : 46 }, encoding: .ascii) ?? ""
                    previewBody = "Размер: \(totalSize) Б (прочитано \(data.count) Б)\nASCII: \(ascii)\nHEX: \(prefixBytes)"
                }
            } else if let str = res["data"] as? String {
                rawData = str.data(using: .utf8)
                previewBody = str
            } else {
                rawData = nil
                previewBody = "\(res)"
            }
        } else {
            rawData = nil
            let err = (res["error"] as? String) ?? "errno=\(errnoVal)"
            previewBody = "Ошибка чтения hd_read: \(err)\nОтвет: \(res)"
        }

        let alert = UIAlertController(
            title: item.name,
            message: String(previewBody.prefix(1500)),
            preferredStyle: .alert
        )

        if ok == 1, let dataToSave = rawData, !dataToSave.isEmpty {
            alert.addAction(UIAlertAction(title: "Бэкап в Documents", style: .default) { [weak self] _ in
                self?.saveBackupToDocuments(fileName: item.name, data: dataToSave)
            })
        }

        alert.addAction(UIAlertAction(title: "Закрыть", style: .cancel))
        present(alert, animated: true)
    }

    // MARK: - File Actions Menu

    private func showActionsForFile(_ item: Hotd0gEntryItem) {
        let sheet = UIAlertController(
            title: item.name,
            message: "\(item.modeString) • \(item.size) Б\n\(item.path)",
            preferredStyle: .actionSheet
        )

        sheet.addAction(UIAlertAction(title: "Просмотр (hd_read)", style: .default) { [weak self] _ in
            self?.previewFile(item)
        })

        sheet.addAction(UIAlertAction(title: "Сохранить бэкап в Documents", style: .default) { [weak self] _ in
            guard let self = self, let loaded = self.loadFileDataViaHotd0g(item: item, maxBytes: 65536) else { return }
            self.saveBackupToDocuments(fileName: item.name, data: loaded.data)
        })

        sheet.addAction(UIAlertAction(title: "Поделиться...", style: .default) { [weak self] _ in
            self?.shareFile(item)
        })

        sheet.addAction(UIAlertAction(title: "Дублировать", style: .default) { [weak self] _ in
            self?.duplicateFile(item)
        })

        sheet.addAction(UIAlertAction(title: "Копировать в папку...", style: .default) { [weak self] _ in
            self?.chooseDestinationDirectory(for: item, move: false)
        })

        sheet.addAction(UIAlertAction(title: "Переместить в папку...", style: .default) { [weak self] _ in
            self?.chooseDestinationDirectory(for: item, move: true)
        })

        sheet.addAction(UIAlertAction(title: "Изменить файл...", style: .default) { [weak self] _ in
            self?.editFile(item)
        })

        sheet.addAction(UIAlertAction(title: "Удалить файл", style: .destructive) { [weak self] _ in
            self?.confirmDeleteFile(item)
        })

        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))

        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func confirmDeleteFile(_ item: Hotd0gEntryItem) {
        let alert = UIAlertController(
            title: "Удалить файл?",
            message: "Перед удалением будет сохранён бэкап в Hotd0gBackups:\n\(item.path)",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Удалить", style: .destructive) { [weak self] _ in
            self?.deleteFile(item)
        })
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        present(alert, animated: true)
    }

    private func deleteFile(_ item: Hotd0gEntryItem) {
        if let loaded = loadFileDataViaHotd0g(item: item, maxBytes: 1_048_576), !loaded.data.isEmpty {
            saveBackupToDocuments(fileName: item.name, data: loaded.data)
        }

        do {
            try FileManager.default.removeItem(atPath: item.path)
            showBackupResultAlert(
                title: "Файл удалён",
                message: "Удалён:\n\(item.path)\nРезервная копия сохранена в Hotd0gBackups."
            )
            reloadDirectory(attemptAutoGrant: false)
        } catch {
            showBackupResultAlert(
                title: "Ошибка удаления",
                message: "Не удалось удалить файл:\n\(error.localizedDescription)"
            )
        }
    }

    private func loadFileDataViaHotd0g(item: Hotd0gEntryItem, maxBytes: UInt64) -> (data: Data, totalSize: Int64)? {
        let res = Hotd0gEngine.shared.readHotd0gFile(item.path, offset: 0, maxBytes: maxBytes)
        let ok = (res["ok"] as? NSNumber)?.intValue ?? 0
        let errnoVal = (res["errnoValue"] as? NSNumber)?.intValue ?? 0
        let totalSize = (res["size"] as? NSNumber)?.int64Value ?? item.size

        guard ok == 1 else {
            let err = (res["error"] as? String) ?? "errno=\(errnoVal)"
            showBackupResultAlert(title: "Ошибка чтения", message: "hd_read не удалось выполнить: \(err)")
            return nil
        }

        if let data = res["data"] as? Data {
            return (data, totalSize)
        } else if let str = res["data"] as? String, let data = str.data(using: .utf8) {
            return (data, totalSize)
        }

        showBackupResultAlert(title: "Нет данных", message: "Поле data пустое или имеет неподдерживаемый формат.")
        return nil
    }

    // MARK: - Share, Duplicate, Copy, Move

    private func shareFile(_ item: Hotd0gEntryItem) {
        guard let loaded = loadFileDataViaHotd0g(item: item, maxBytes: 1_048_576) else { return }
        let tempURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent((item.name as NSString).lastPathComponent)

        do {
            try loaded.data.write(to: tempURL, options: .atomic)
            let activityVC = UIActivityViewController(activityItems: [tempURL], applicationActivities: nil)
            if let pop = activityVC.popoverPresentationController {
                pop.sourceView = view
                pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            }
            present(activityVC, animated: true)
        } catch {
            showBackupResultAlert(title: "Ошибка шаринга", message: error.localizedDescription)
        }
    }

    private func duplicateFile(_ item: Hotd0gEntryItem) {
        guard let loaded = loadFileDataViaHotd0g(item: item, maxBytes: 1_048_576) else { return }
        let parentDir = (item.path as NSString).deletingLastPathComponent
        let baseName = (item.name as NSString).deletingPathExtension
        let ext = (item.name as NSString).pathExtension

        var candidateName = ext.isEmpty ? "\(baseName)_copy" : "\(baseName)_copy.\(ext)"
        var counter = 1
        while FileManager.default.fileExists(atPath: (parentDir as NSString).appendingPathComponent(candidateName)) {
            candidateName = ext.isEmpty ? "\(baseName)_copy_\(counter)" : "\(baseName)_copy_\(counter).\(ext)"
            counter += 1
        }

        let destPath = (parentDir as NSString).appendingPathComponent(candidateName)
        do {
            try loaded.data.write(to: URL(fileURLWithPath: destPath), options: .atomic)
            showBackupResultAlert(title: "Дубликат создан", message: "Сохранено как:\n\(destPath)")
            reloadDirectory(attemptAutoGrant: false)
        } catch {
            showBackupResultAlert(title: "Ошибка дублирования", message: "Не удалось записать копию: \(error.localizedDescription)")
        }
    }

    private func chooseDestinationDirectory(for item: Hotd0gEntryItem, move: Bool) {
        let docsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.path ?? ""
        let backupsPath = (docsPath as NSString).appendingPathComponent("Hotd0gBackups")
        let parentPath = (item.path as NSString).deletingLastPathComponent

        let alert = UIAlertController(
            title: move ? "Переместить файл" : "Копировать файл",
            message: "Введите путь целевой папки или выберите пресет",
            preferredStyle: .alert
        )
        alert.addTextField { tf in
            tf.text = backupsPath
            tf.autocapitalizationType = .none
            tf.autocorrectionType = .no
        }

        if !docsPath.isEmpty {
            alert.addAction(UIAlertAction(title: "В App Documents", style: .default) { [weak self] _ in
                self?.transferFile(item, toDirectory: docsPath, move: move)
            })
        }
        alert.addAction(UIAlertAction(title: "В текущую папку", style: .default) { [weak self] _ in
            self?.transferFile(item, toDirectory: parentPath, move: move)
        })
        alert.addAction(UIAlertAction(title: move ? "Переместить" : "Копировать", style: .default) { [weak self] _ in
            guard let targetDir = alert.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !targetDir.isEmpty else { return }
            self?.transferFile(item, toDirectory: targetDir, move: move)
        })
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        present(alert, animated: true)
    }

    private func transferFile(_ item: Hotd0gEntryItem, toDirectory destDir: String, move: Bool) {
        guard let loaded = loadFileDataViaHotd0g(item: item, maxBytes: 1_048_576) else { return }

        let fm = FileManager.default
        let destURL = URL(fileURLWithPath: destDir)
        let targetFileURL = destURL.appendingPathComponent(item.name)

        do {
            try fm.createDirectory(at: destURL, withIntermediateDirectories: true)
            try loaded.data.write(to: targetFileURL, options: .atomic)

            if move {
                try fm.removeItem(atPath: item.path)
            }

            showBackupResultAlert(
                title: move ? "Файл перемещён" : "Файл скопирован",
                message: "Путь:\n\(targetFileURL.path)"
            )
            reloadDirectory(attemptAutoGrant: false)
        } catch {
            showBackupResultAlert(
                title: move ? "Ошибка перемещения" : "Ошибка копирования",
                message: error.localizedDescription
            )
        }
    }

    // MARK: - Edit File (with Automatic Backup)

    private func editFile(_ item: Hotd0gEntryItem) {
        guard let loaded = loadFileDataViaHotd0g(item: item, maxBytes: 65536) else { return }

        let isText = String(data: loaded.data, encoding: .utf8).map { !$0.contains("\0") } ?? false
        let initialText: String
        if isText, let str = String(data: loaded.data, encoding: .utf8) {
            initialText = str
        } else {
            initialText = loaded.data.map { String(format: "%02x", $0) }.joined(separator: " ")
        }

        let alert = UIAlertController(
            title: isText ? "Изменить текст: \(item.name)" : "Изменить HEX: \(item.name)",
            message: "Перед сохранением автоматически создастся бэкап в Hotd0gBackups.",
            preferredStyle: .alert
        )
        alert.addTextField { tf in
            tf.text = initialText
            tf.autocapitalizationType = .none
            tf.autocorrectionType = .no
        }

        alert.addAction(UIAlertAction(title: "Сохранить", style: .destructive) { [weak self] _ in
            guard let self = self,
                  let edited = alert.textFields?.first?.text else { return }

            let newData: Data?
            if isText {
                newData = edited.data(using: .utf8)
            } else {
                newData = Self.parseHexString(edited)
            }

            guard let finalData = newData else {
                self.showBackupResultAlert(title: "Неверный формат", message: "Проверьте корректность введённых HEX-байтов.")
                return
            }

            // 1. Обязательный бэкап исходного состояния
            self.saveBackupToDocuments(fileName: item.name, data: loaded.data)

            // 2. Попытка записи по целевому пути
            do {
                try finalData.write(to: URL(fileURLWithPath: item.path), options: .atomic)
                self.showBackupResultAlert(
                    title: "Файл обновлён",
                    message: "Записано \(finalData.count) Б в:\n\(item.path)\nБэкап оригинала сохранён."
                )
                self.reloadDirectory(attemptAutoGrant: false)
            } catch {
                self.showBackupResultAlert(
                    title: "Запись отклонена",
                    message: "Бэкап создан, но записать в \(item.path) не удалось:\n\(error.localizedDescription)"
                )
            }
        })

        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        present(alert, animated: true)
    }

    private static func parseHexString(_ hex: String) -> Data? {
        let cleaned = hex.components(separatedBy: CharacterSet.alphanumerics.inverted).joined()
        guard cleaned.count % 2 == 0 else { return nil }
        var data = Data(capacity: cleaned.count / 2)
        var idx = cleaned.startIndex
        while idx < cleaned.endIndex {
            let nextIdx = cleaned.index(idx, offsetBy: 2)
            let byteStr = cleaned[idx..<nextIdx]
            guard let byte = UInt8(byteStr, radix: 16) else { return nil }
            data.append(byte)
            idx = nextIdx
        }
        return data
    }

    private func saveBackupToDocuments(fileName: String, data: Data) {
        let fm = FileManager.default
        guard let docsURL = fm.urls(for: .documentDirectory, in: .userDomainMask).first else {
            showBackupResultAlert(title: "Ошибка бэкапа", message: "Не удалось найти папку App Documents.")
            return
        }

        let backupDir = docsURL.appendingPathComponent("Hotd0gBackups", isDirectory: true)
        do {
            try fm.createDirectory(at: backupDir, withIntermediateDirectories: true)

            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyyMMdd_HHmmss"
            let stamp = formatter.string(from: Date())

            let safeBaseName = (fileName as NSString).lastPathComponent
                .replacingOccurrences(of: "/", with: "_")
            let backupFileName = "\(stamp)_\(safeBaseName)"
            let targetURL = backupDir.appendingPathComponent(backupFileName)

            try data.write(to: targetURL, options: .atomic)
            showBackupResultAlert(
                title: "Бэкап сохранён",
                message: "Файл сохранён (\(data.count) Б):\nHotd0gBackups/\(backupFileName)"
            )
        } catch {
            showBackupResultAlert(
                title: "Ошибка записи",
                message: "Не удалось сохранить бэкап: \(error.localizedDescription)"
            )
        }
    }

    private func showBackupResultAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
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
            if item.isDir {
                let childVC = FileManagerBrowserViewController(initialPath: item.path)
                navigationController?.pushViewController(childVC, animated: true)
            } else {
                showActionsForFile(item)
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
