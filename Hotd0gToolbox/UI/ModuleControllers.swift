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
