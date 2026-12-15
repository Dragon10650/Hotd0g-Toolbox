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
    private var textView: UITextView?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Совместимость Hotd0g"
        let tv = makeStyledTextView(text: "")
        self.textView = tv
        attachSingleTextView(tv, to: view)

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "hd_connect",
            style: .plain,
            target: self,
            action: #selector(runConnectCheck)
        )

        Hotd0gEngine.shared.configureLogger { [weak self] line in
            guard let self = self, let current = self.textView?.text else { return }
            self.textView?.text = current + "\n[LOG] \(line)"
        }

        renderReport(connectInfo: nil, identityInfo: nil)
    }

    @objc private func runConnectCheck() {
        let conn = Hotd0gEngine.shared.connectHotd0g()
        let ident = Hotd0gEngine.shared.fetchIdentity()
        renderReport(connectInfo: conn, identityInfo: ident)
    }

    private func renderReport(connectInfo: [String: Any]?, identityInfo: [String: Any]?) {
        let report = Hotd0gEngine.shared.generateCompatibilityReport()
        let dirsText = report.directories.map { d in
            "• \(d.title) [R:\(d.canRead ? "OK" : "NO") / W:\(d.canWrite ? "OK" : "NO")]\n  \(d.path)"
        }.joined(separator: "\n")
        let warnsText = report.warnings.map { "⚠ \($0)" }.joined(separator: "\n")

        let connText = connectInfo.map { "\($0)" } ?? "Нажмите «hd_connect» в правом верхнем углу для вызова"
        let identText = identityInfo.map { "\($0)" } ?? "Не запрашивалось"

        textView?.text = """
        ОС: \(report.osVersion)
        Архитектура: \(report.architecture)
        Устройство: \(report.deviceModel)
        Статус движка: \(Hotd0gEngine.shared.lastInitializationMessage)

        hd_connect():
        \(connText)

        hd_identity():
        \(identText)

        Директории:
        \(dirsText)

        Ограничения и предупреждения:
        \(warnsText)
        """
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
