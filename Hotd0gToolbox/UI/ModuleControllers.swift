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

    private func parseEntries(_ rawEntries: [[String: Any]], basePath: String) -> [Hotd0gEntryItem] {
        var parsed: [Hotd0gEntryItem] = []
        parsed.reserveCapacity(rawEntries.count)

        for dict in rawEntries {
            let name = (dict["name"] as? String) ?? ""
            if name.isEmpty { continue }

            let path = (dict["path"] as? String) ?? ((basePath as NSString).appendingPathComponent(name))
            let isDir = ((dict["isDir"] as? NSNumber)?.intValue ?? 0) != 0
            let size = (dict["size"] as? NSNumber)?.int64Value ?? 0
            let modeString = (dict["modeString"] as? String) ?? (isDir ? "drwxr-xr-x" : "-rw-r--r--")
            let readable = ((dict["readable"] as? NSNumber)?.intValue ?? 1) != 0
            let writable = ((dict["writable"] as? NSNumber)?.intValue ?? 0) != 0

            let item = Hotd0gEntryItem(
                name: name,
                path: path,
                isDir: isDir,
                size: size,
                modeString: modeString,
                readable: readable,
                writable: writable
            )
            parsed.append(item)
        }

        parsed.sort { (lhs: Hotd0gEntryItem, rhs: Hotd0gEntryItem) -> Bool in
            if lhs.isDir != rhs.isDir {
                return lhs.isDir && !rhs.isDir
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }


        return parsed
    }

final class Hotd0gLogStore {
    static let shared = Hotd0gLogStore()
    private let queue = DispatchQueue(label: "hotd0g.compat.log")

    let logURL: URL = {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("Hotd0gLogs", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("hotd0g-compat.log")
    }()

    func append(_ line: String) {
        let formatter = ISO8601DateFormatter()
        let entry = "[\(formatter.string(from: Date()))] \(line)\n"
        guard let data = entry.data(using: .utf8) else { return }

        queue.async {
            let fm = FileManager.default
            if fm.fileExists(atPath: self.logURL.path) {
                if let handle = try? FileHandle(forWritingTo: self.logURL) {
                    defer { try? handle.close() }
                    _ = try? handle.seekToEnd()
                    try? handle.write(contentsOf: data)
                }
            } else {
                try? data.write(to: self.logURL, options: .atomic)
            }
        }
    }

    func readAll() -> String {
        (try? String(contentsOf: logURL, encoding: .utf8)) ?? ""
    }

    func deleteAll() throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: logURL.path) {
            try fm.removeItem(at: logURL)
        }
    }
}

final class CompatibilityDetailViewController: UIViewController, UITextFieldDelegate {
    private var pathField: UITextField?
    private var textView: UITextView?
    private var logLines: [String] = []
    private var lastConnectInfo: [String: Any]?
    private var lastIdentityInfo: [String: Any]?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Совместимость Hotd0g"
        view.backgroundColor = ToolboxTheme.background

        let field = UITextField()
        field.translatesAutoresizingMaskIntoConstraints = false
        field.borderStyle = .roundedRect
        field.backgroundColor = ToolboxTheme.cardSurface
        field.textColor = ToolboxTheme.textPrimary
        field.tintColor = ToolboxTheme.accentOrange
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
        let btnExport = makeActionButton(title: "export log", action: #selector(exportLogsTapped))
        let btnClear = makeActionButton(title: "clear log", action: #selector(deleteLogsTapped))

        let row1 = UIStackView(arrangedSubviews: [btnStatus, btnGrant, btnFid])
        row1.axis = .horizontal
        row1.distribution = .fillEqually
        row1.spacing = 8
        
        let row2 = UIStackView(arrangedSubviews: [btnPhotos, btnList, btnRead])
        row2.axis = .horizontal
        row2.distribution = .fillEqually
        row2.spacing = 8
        
        let row3 = UIStackView(arrangedSubviews: [btnExport, btnClear])
        row3.axis = .horizontal
        row3.distribution = .fillEqually
        row3.spacing = 8
        
        let controlsStack = UIStackView(arrangedSubviews: [field, row1, row2, row3])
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
        btn.setTitleColor(ToolboxTheme.textPrimary, for: .normal)
        btn.backgroundColor = ToolboxTheme.cardSurface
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
        Hotd0gLogStore.shared.append(entry)
        renderReport(connectInfo: lastConnectInfo, identityInfo: lastIdentityInfo)
    }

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
        let res = Hotd0gEngine.shared.grantAccess(
            path: target,
            route: .bookmark,
            requireWritable: true,
            forceBypassCache: true
        )
        appendLog("hd_grant(\(target)) -> \(res)")
    }

    @objc private func onFidGrant() {
        view.endEditing(true)
        let target = currentTarget()
        let res = Hotd0gEngine.shared.grantAccess(
            path: target,
            route: .fileID,
            requireWritable: true,
            forceBypassCache: true
        )
        appendLog("hd_fid_grant(\(target)) -> \(res)")
    }

    @objc private func onPhotosGrant() {
        view.endEditing(true)
        let target = currentTarget()
        let res = Hotd0gEngine.shared.grantAccess(
            path: target,
            route: .photosProvider,
            requireWritable: true,
            forceBypassCache: true
        )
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

    @objc private func exportLogsTapped() {
        let text = Hotd0gLogStore.shared.readAll()
        let exportURL = FileManager.default.temporaryDirectory.appendingPathComponent("hotd0g-compat.log")
        try? text.data(using: .utf8)?.write(to: exportURL, options: .atomic)

        let vc = UIActivityViewController(activityItems: [exportURL], applicationActivities: nil)
        present(vc, animated: true)
    }

    @objc private func deleteLogsTapped() {
        do {
            try Hotd0gLogStore.shared.deleteAll()
            logLines.removeAll()
            textView?.text = ""
            appendLog("Логи удалены")
        } catch {
            appendLog("Ошибка удаления: \(error.localizedDescription)")
        }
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

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}

final class TendiesManagerViewController: UIViewController {
    private static var didAttachLogHandler = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Tendies Manager"
        view.backgroundColor = .systemGroupedBackground

        attachLogHandlerIfNeeded()

        let wallpaperVC = HDTendiesWallpaperViewController()
        addChild(wallpaperVC)
        wallpaperVC.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(wallpaperVC.view)

        NSLayoutConstraint.activate([
            wallpaperVC.view.topAnchor.constraint(equalTo: view.topAnchor),
            wallpaperVC.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            wallpaperVC.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            wallpaperVC.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        wallpaperVC.didMove(toParent: self)
    }

    private func attachLogHandlerIfNeeded() {
        guard !Self.didAttachLogHandler else { return }
        Self.didAttachLogHandler = true

        HDTendiesWallpaperManager.shared().logHandler = { level, message in
            let line = "[Tendies][\(level)] \(message)"
            NSLog("%@", line)
            Hotd0gLogStore.shared.append(line)
        }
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
    private var currentPath: String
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
        view.backgroundColor = ToolboxTheme.background

        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(barButtonSystemItem: .refresh, target: self, action: #selector(onRefreshTapped)),
            UIBarButtonItem(title: "Путь", style: .plain, target: self, action: #selector(onChangePathTapped))
        ]

        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
        statusLabel.textColor = ToolboxTheme.accentOrange
        statusLabel.backgroundColor = ToolboxTheme.cardSurface
        statusLabel.numberOfLines = 2
        statusLabel.textAlignment = .left

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = ToolboxTheme.background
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
        let targetPath = canonicalPath(currentPath)
        attemptedGrantPaths.remove(targetPath)
        Hotd0gEngine.shared.resetGrantCache()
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

    private var attemptedGrantPaths = Set<String>()
    private var isReloadingDirectory = false
    private var lastDirectoryErrorText: String?

    private func canonicalPath(_ rawPath: String) -> String {
        let trimmed = (rawPath as NSString).standardizingPath
        if trimmed == "/var/mobile" { return "/private/var/mobile" }
        if trimmed.hasPrefix("/var/mobile/") {
            return "/private" + trimmed
        }
        return trimmed
    }

    private func isMediaTreePath(_ path: String) -> Bool {
        path == "/private/var/mobile/Media" || path.hasPrefix("/private/var/mobile/Media/")
    }

    private func isAlreadyAccessible(path: String, status: [String: Any]) -> Bool {
        let readable = ((status["readable"] as? NSNumber)?.intValue ?? 0) != 0
        let listable = ((status["listable"] as? NSNumber)?.intValue ?? 0) != 0
        if readable || listable { return true }
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: path, isDirectory: &isDir) {
            return FileManager.default.isReadableFile(atPath: path)
        }
        return false
    }

    private func needsPhotosGrant(path: String) -> Bool {
        path == "/private/var/mobile/Media" || path.hasPrefix("/private/var/mobile/Media/") ||
        path == "/private/var/mobile/Containers" || path.hasPrefix("/private/var/mobile/Containers/")
    }

    private var fidFailedPaths = Set<String>()

    private func isWritableAccessible(_ status: [String: Any]) -> Bool {
        ((status["writable"] as? NSNumber)?.intValue ?? 0) != 0
    }

    private func tokenClassLabel(_ grantRes: [String: Any]) -> String {
        (grantRes["tokenClass"] as? String) ?? "unknown"
    }

    private func needsWritableAutoGrant(path: String) -> Bool {
        let prefixes = [
            "/private/var/mobile/Containers/Data/Application",
            "/private/var/mobile/Containers/Data/InternalDaemon",
            "/private/var/mobile/Containers/Data/PluginKitPlugin",
            "/private/var/mobile/Containers/Shared/AppGroup",
            "/private/var/mobile/Media"
        ]
        return prefixes.contains { prefix in
            path == prefix || path.hasPrefix(prefix + "/")
        }
    }


    private func isHardDeniedForFID(_ path: String) -> Bool {
        path.hasSuffix("/.com.apple.mobile_container_manager.metadata.plist")
            || path == "/private/var/containers/Bundle/Application"
            || path == "/var/containers/Bundle/Application"
            || path == "/private/var/mobile/Containers/Data/Application"
            || path == "/private/var/mobile/Containers/Data"
    }

    private func ensureAccessIfNeeded(
        engine: Hotd0gEngine,
        path: String,
        requireWritable: Bool = false
    ) -> (ok: Bool, writable: Bool, summary: String) {
        let initialStatus = engine.inspectPath(path)
        let initialReadable = isAlreadyAccessible(path: path, status: initialStatus)
        let initialWritable = isWritableAccessible(initialStatus)
        if initialReadable && (!requireWritable || initialWritable) {
            return (true, initialWritable, "direct_ok(\(initialWritable ? "rw" : "r"))")
        }

        let bypassCache = requireWritable && initialReadable && !initialWritable
        if !bypassCache && attemptedGrantPaths.contains(path) {
            return (false, initialWritable, "already_attempted")
        }
        attemptedGrantPaths.insert(path)

        var notes: [String] = []

        // 1. Bookmark с учётом требования RW
        let grantRes = engine.grantAccess(
            path: path,
            route: .bookmark,
            requireWritable: requireWritable,
            forceBypassCache: bypassCache
        )
        let gStage = (grantRes["stage"] as? String) ?? "bookmark"
        let gErr = (grantRes["error"] as? String) ?? ""
        notes.append("hd_grant(\(gStage),tok=\(tokenClassLabel(grantRes))\(gErr.isEmpty ? "" : ":\(gErr)"))")

        var afterStatus = engine.inspectPath(path)
        var afterReadable = isAlreadyAccessible(path: path, status: afterStatus)
        var afterWritable = isWritableAccessible(afterStatus)
        if afterReadable && (!requireWritable || afterWritable) {
            Hotd0gLogStore.shared.append("GRANT OK \(path) W:\(afterWritable ? 1 : 0) via \(notes.joined(separator: " -> "))")
            return (true, afterWritable, notes.joined(separator: " -> "))
        }

        // 2. PhotosFileProvider для RW или обхода read-only родителя
        if needsPhotosGrant(path: path) {
            let photosRes = engine.grantAccess(
                path: path,
                route: .photosProvider,
                requireWritable: requireWritable,
                forceBypassCache: true
            )
            let pStage = (photosRes["stage"] as? String) ?? "photos"
            let pErr = (photosRes["error"] as? String) ?? ""
            notes.append("hd_grant_photos(\(pStage),tok=\(tokenClassLabel(photosRes))\(pErr.isEmpty ? "" : ":\(pErr)"))")

            afterStatus = engine.inspectPath(path)
            afterReadable = isAlreadyAccessible(path: path, status: afterStatus)
            afterWritable = isWritableAccessible(afterStatus)
            if afterReadable && (!requireWritable || afterWritable) {
                Hotd0gLogStore.shared.append("GRANT PHOTOS OK \(path) W:\(afterWritable ? 1 : 0) via \(notes.joined(separator: " -> "))")
                return (true, afterWritable, notes.joined(separator: " -> "))
            }
        }

        // 3. fileID только если ещё нет доступа и путь не в списке отказанных/тяжёлых
        if !afterReadable && !isHardDeniedForFID(path) && !fidFailedPaths.contains(path) {
            let fidRes = engine.grantAccess(
                path: path,
                route: .fileID,
                requireWritable: requireWritable,
                forceBypassCache: false
            )
            let fStage = (fidRes["stage"] as? String) ?? "fid"
            let fErr = (fidRes["error"] as? String) ?? ""
            let fErrno = (fidRes["errnoValue"] as? NSNumber)?.intValue ?? 0
            notes.append("hd_fid_grant(\(fStage),tok=\(tokenClassLabel(fidRes))\(fErr.isEmpty ? "" : ":\(fErr)"))")

            afterStatus = engine.inspectPath(path)
            afterReadable = isAlreadyAccessible(path: path, status: afterStatus)
            afterWritable = isWritableAccessible(afterStatus)
            if afterReadable && (!requireWritable || afterWritable) {
                Hotd0gLogStore.shared.append("GRANT FID OK \(path) W:\(afterWritable ? 1 : 0) via \(notes.joined(separator: " -> "))")
                return (true, afterWritable, notes.joined(separator: " -> "))
            }
            if fStage == "no-inode" || fStage == "refused" || fErrno == 1 {
                fidFailedPaths.insert(path)
            }
        }

        let summary = notes.joined(separator: " -> ")
        if afterReadable {
            Hotd0gLogStore.shared.append("GRANT RO \(path) W:\(afterWritable ? 1 : 0): \(summary)")
            return (true, afterWritable, summary)
        }
        Hotd0gLogStore.shared.append("GRANT FAIL \(path): \(summary)")
        return (false, afterWritable, summary)
    }

    
    private func listViaFileManagerFallback(at path: String) -> [Hotd0gEntryItem]? {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: path) else { return nil }

        var items: [Hotd0gEntryItem] = []
        items.reserveCapacity(names.count)

        for name in names {
            let fullPath = (path as NSString).appendingPathComponent(name)
            let attrs = (try? fm.attributesOfItem(atPath: fullPath)) ?? [:]
            let fileType = attrs[.type] as? FileAttributeType
            let isDir = fileType == .typeDirectory
            let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
            let posix = (attrs[.posixPermissions] as? NSNumber)?.intValue ?? (isDir ? 0o755 : 0o644)
            let modeString = String(format: "%@%03o", isDir ? "d" : "-", posix & 0o777)

            items.append(
                Hotd0gEntryItem(
                    name: name,
                    path: fullPath,
                    isDir: isDir,
                    size: size,
                    modeString: modeString,
                    readable: fm.isReadableFile(atPath: fullPath),
                    writable: fm.isWritableFile(atPath: fullPath)
                )
            )
        }

        items.sort { (lhs: Hotd0gEntryItem, rhs: Hotd0gEntryItem) -> Bool in
            if lhs.isDir != rhs.isDir { return lhs.isDir && !rhs.isDir }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        return items
    }

    func reloadDirectory(attemptAutoGrant: Bool = true, allowMobileDocsFallback: Bool = true) {
        guard !isReloadingDirectory else { return }
        isReloadingDirectory = true
        defer { isReloadingDirectory = false }

        let engine = Hotd0gEngine.shared
        let targetPath = canonicalPath(currentPath)
        currentPath = targetPath
        let lastComponent = (targetPath as NSString).lastPathComponent
        title = lastComponent.isEmpty ? "/" : lastComponent

            var grantStage = "none"
        var grantError = ""

        if attemptAutoGrant {
            let wantWritable = needsWritableAutoGrant(path: targetPath)
            let grantResult = ensureAccessIfNeeded(
                engine: engine,
                path: targetPath,
                requireWritable: wantWritable
            )
            grantStage = grantResult.summary
            if !grantResult.ok {
                grantError = grantResult.summary
            }
        }


        let status = engine.inspectPath(targetPath)
        let listable = ((status["listable"] as? NSNumber)?.intValue ?? 0) != 0
        let readable = ((status["readable"] as? NSNumber)?.intValue ?? 0) != 0

        let listRes = engine.listHotd0gPath(targetPath)
        let ok = ((listRes["ok"] as? NSNumber)?.intValue ?? 0) != 0
        let errnoValue = (listRes["errnoValue"] as? NSNumber)?.intValue ?? 0

        if ok, let rawEntries = listRes["entries"] as? [[String: Any]] {
            entries = parseEntries(rawEntries, basePath: targetPath)
            lastDirectoryErrorText = nil
            statusLabel.textColor = .systemGreen
            statusLabel.text = "ok=1 errno=\(errnoValue) • \(entries.count) эл. • \(targetPath)"
            Hotd0gLogStore.shared.append("FM OK path=\(targetPath) count=\(entries.count) grant=\(grantStage)")
            tableView.reloadData()
            return
        }

        if isMediaTreePath(targetPath), (readable || listable || FileManager.default.isReadableFile(atPath: targetPath)),
           let fmItems = listViaFileManagerFallback(at: targetPath) {
            entries = fmItems
            lastDirectoryErrorText = nil
            statusLabel.textColor = ToolboxTheme.accentOrange
            statusLabel.text = "fm_fallback (hd_ok=\(ok ? 1 : 0) errno=\(errnoValue)) • \(entries.count) эл. • \(targetPath)"
            Hotd0gLogStore.shared.append("FM FALLBACK path=\(targetPath) count=\(entries.count) errno=\(errnoValue)")
            tableView.reloadData()
            return
        }

        let statusErrno = (status["errnoValue"] as? NSNumber)?.intValue ?? 0
        let diag = [
            "path=\(targetPath)",
            "ok=\(ok ? 1 : 0)",
            "errno=\(errnoValue)",
            "st_errno=\(statusErrno)",
            "R:\(readable ? 1 : 0)/L:\(listable ? 1 : 0)",
            grantStage != "none" ? "grant_stage=\(grantStage)" : nil,
            !grantError.isEmpty ? "grant_err=\(grantError)" : nil
        ].compactMap { $0 }.joined(separator: " • ")

        lastDirectoryErrorText = diag
        NSLog("[Hotd0gFM] list failed: %@", diag)
        Hotd0gLogStore.shared.append("FM FAIL \(diag)")

        entries = []
        statusLabel.textColor = .systemRed
        statusLabel.text = diag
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
                self?.saveBackupToDocuments(fileName: item.name, data: dataToSave, originalPath: item.path)
            })
        }

        alert.addAction(UIAlertAction(title: "Закрыть", style: .cancel))
        present(alert, animated: true)
    }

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
            self.saveBackupToDocuments(fileName: item.name, data: loaded.data, originalPath: item.path)
        })

        sheet.addAction(UIAlertAction(title: "Поделиться...", style: .default) { [weak self] _ in
            self?.shareFile(item)
        })

        sheet.addAction(UIAlertAction(title: "Копировать путь", style: .default) { [weak self] _ in
            self?.copyFilePath(item)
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
            saveBackupToDocuments(fileName: item.name, data: loaded.data, originalPath: item.path)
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

    private func copyFilePath(_ item: Hotd0gEntryItem) {
        let normalizedPath = canonicalPath(item.path)
        UIPasteboard.general.string = normalizedPath
        showBackupResultAlert(title: "Путь скопирован", message: normalizedPath)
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

            self.saveBackupToDocuments(fileName: item.name, data: loaded.data, originalPath: item.path)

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

    private func saveBackupToDocuments(fileName: String, data: Data, originalPath: String? = nil) {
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
        if let orig = originalPath, !orig.isEmpty {
            Hotd0gBackupManifest.recordOriginalPath(
                canonicalPath(orig),
                forBackupFileName: backupFileName
            )
        }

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

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        entries.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "EntryCell", for: indexPath)
        let item = entries[indexPath.row]
        var config = cell.defaultContentConfiguration()
        let prefix = item.isDir ? "[DIR] " : "[FILE] "
        config.text = prefix + item.name
        config.textProperties.color = item.isDir ? .systemCyan : ToolboxTheme.textPrimary
        config.textProperties.font = .monospacedSystemFont(ofSize: 14, weight: item.isDir ? .semibold : .regular)

        let rwTag = "R:\(item.readable ? "1" : "0")/W:\(item.writable ? "1" : "0")"
        config.secondaryText = "\(item.modeString) • \(item.size) Б • \(rwTag)"
        config.secondaryTextProperties.color = .secondaryLabel
        config.secondaryTextProperties.font = .monospacedSystemFont(ofSize: 11, weight: .regular)

        cell.contentConfiguration = config
        cell.backgroundColor = ToolboxTheme.cardSurface
        cell.accessoryType = item.isDir ? .disclosureIndicator : .none
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let item = entries[indexPath.row]
        if item.isDir {
            let childVC = FileManagerBrowserViewController(initialPath: item.path)
            navigationController?.pushViewController(childVC, animated: true)
        } else {
            showActionsForFile(item)
        }
    }
}

private struct AppContainerEntry {
    let name: String
    let rootPath: String
    let isAccessible: Bool
    let statusSummary: String
}

final class AppDataManagerViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate {
    private let searchBar = UISearchBar()
    private let summaryLabel = UILabel()
    private let tableView = UITableView(frame: .zero, style: .plain)

    private var allContainers: [AppContainerEntry] = []
    private var filteredContainers: [AppContainerEntry] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Данные приложений"
        view.backgroundColor = ToolboxTheme.background
        view.overrideUserInterfaceStyle = .dark

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .refresh,
            target: self,
            action: #selector(onRefreshTapped)
        )

        searchBar.translatesAutoresizingMaskIntoConstraints = false
        searchBar.searchBarStyle = .minimal
        searchBar.placeholder = "Поиск контейнера или пути..."
        searchBar.tintColor = ToolboxTheme.accentOrange
        searchBar.barStyle = .black
        searchBar.delegate = self

        summaryLabel.translatesAutoresizingMaskIntoConstraints = false
        summaryLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        summaryLabel.textColor = ToolboxTheme.accentOrange
        summaryLabel.backgroundColor = ToolboxTheme.cardSurface
        summaryLabel.numberOfLines = 2

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = ToolboxTheme.background
        tableView.separatorColor = UIColor(white: 0.2, alpha: 1)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "AppContainerCell")

        view.addSubview(searchBar)
        view.addSubview(summaryLabel)
        view.addSubview(tableView)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            searchBar.topAnchor.constraint(equalTo: guide.topAnchor, constant: 4),
            searchBar.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 6),
            searchBar.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -6),

            summaryLabel.topAnchor.constraint(equalTo: searchBar.bottomAnchor, constant: 4),
            summaryLabel.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 12),
            summaryLabel.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -12),

            tableView.topAnchor.constraint(equalTo: summaryLabel.bottomAnchor, constant: 6),
            tableView.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: guide.bottomAnchor)
        ])

        reloadContainers()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reloadContainers()
    }

    @objc private func onRefreshTapped() {
        reloadContainers()
    }

    private func canonicalPath(_ rawPath: String) -> String {
        let trimmed = (rawPath as NSString).standardizingPath
        if trimmed == "/var/mobile" { return "/private/var/mobile" }
        if trimmed.hasPrefix("/var/mobile/") { return "/private" + trimmed }
        return trimmed
    }

    private func reloadContainers() {
        let discovered = AppDataService.shared.discoverContainers()

        let allowedPrefix = "/private/var/mobile/Containers/Data/Application/"
        let ownDocs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.path ?? ""
        let ownRoot = canonicalPath((ownDocs as NSString).deletingLastPathComponent)

        var seen = Set<String>()
        let entries: [AppContainerEntry] = discovered.compactMap { c in
            let normPath = canonicalPath(c.rootPath)
            let isOwn = normPath == ownRoot || normPath.hasPrefix(ownRoot + "/")
            let isAppData = normPath.hasPrefix(allowedPrefix)
            guard isOwn || isAppData else { return nil }
            guard seen.insert(normPath).inserted else { return nil }

            let st = Hotd0gEngine.shared.inspectPath(normPath)
            let readable = ((st["readable"] as? NSNumber)?.intValue ?? 0) != 0
            let listable = ((st["listable"] as? NSNumber)?.intValue ?? 0) != 0
            let writable = ((st["writable"] as? NSNumber)?.intValue ?? 0) != 0
            let accessible = c.isAccessible || readable || listable
            let summary = "R:\(readable ? 1 : 0)/L:\(listable ? 1 : 0)/W:\(writable ? 1 : 0) • \(normPath)"
            return AppContainerEntry(
                name: c.name,
                rootPath: normPath,
                isAccessible: accessible,
                statusSummary: summary
            )
        }


        allContainers = entries.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        applyFilter(query: searchBar.text ?? "")
    }

    private func applyFilter(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.isEmpty {
            filteredContainers = allContainers
        } else {
            filteredContainers = allContainers.filter {
                $0.name.lowercased().contains(trimmed) || $0.rootPath.lowercased().contains(trimmed)
            }
        }

        let accessibleCount = allContainers.filter { $0.isAccessible }.count
        summaryLabel.text = "Контейнеров: \(filteredContainers.count)/\(allContainers.count) • Доступно: \(accessibleCount)\nKeychain и базы TCC недоступны"
        tableView.reloadData()
    }

    private func showActions(for entry: AppContainerEntry) {
        let sheet = UIAlertController(
            title: entry.name,
            message: entry.rootPath,
            preferredStyle: .actionSheet
        )

        sheet.addAction(UIAlertAction(title: "Открыть в файловом менеджере", style: .default) { [weak self] _ in
            let browser = FileManagerBrowserViewController(initialPath: entry.rootPath)
            self?.navigationController?.pushViewController(browser, animated: true)
        })

        sheet.addAction(UIAlertAction(title: "Проверить доступ (hd_status + grant)", style: .default) { [weak self] _ in
            self?.checkAccess(for: entry)
        })

        sheet.addAction(UIAlertAction(title: "Копировать путь", style: .default) { [weak self] _ in
            UIPasteboard.general.string = entry.rootPath
            self?.showInfoAlert(title: "Путь скопирован", message: entry.rootPath)
        })

        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))

        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func checkAccess(for entry: AppContainerEntry) {
        let engine = Hotd0gEngine.shared
        var grantRes = engine.grantAccess(
            path: entry.rootPath,
            route: .bookmark,
            requireWritable: true,
            forceBypassCache: true
        )
        var statusRes = engine.inspectPath(entry.rootPath)
        let writable = ((statusRes["writable"] as? NSNumber)?.intValue ?? 0) != 0

        if !writable {
            grantRes = engine.grantAccess(
                path: entry.rootPath,
                route: .photosProvider,
                requireWritable: true,
                forceBypassCache: true
            )
            statusRes = engine.inspectPath(entry.rootPath)
        }

        reloadContainers()
        showInfoAlert(
            title: "Диагностика: \(entry.name)",
            message: "grant: \(grantRes)\n\nstatus: \(statusRes)"
        )
    }


    private func showInfoAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: String(message.prefix(1500)), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    // MARK: - UISearchBarDelegate

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        applyFilter(query: searchText)
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
    }

    // MARK: - UITableViewDataSource

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        filteredContainers.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "AppContainerCell", for: indexPath)
        let entry = filteredContainers[indexPath.row]

        var config = cell.defaultContentConfiguration()
        config.text = entry.name
        config.textProperties.color = ToolboxTheme.textPrimary
        config.textProperties.font = .monospacedSystemFont(ofSize: 13, weight: .semibold)

        config.secondaryText = entry.statusSummary
        config.secondaryTextProperties.color = entry.isAccessible ? .systemGreen : .systemOrange
        config.secondaryTextProperties.font = .monospacedSystemFont(ofSize: 11, weight: .regular)

        config.image = UIImage(systemName: entry.isAccessible ? "folder.badge.checkmark" : "folder.badge.questionmark")
        config.imageProperties.tintColor = entry.isAccessible ? .systemGreen : ToolboxTheme.accentOrange

        cell.contentConfiguration = config
        cell.backgroundColor = ToolboxTheme.cardSurface
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    // MARK: - UITableViewDelegate

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        searchBar.resignFirstResponder()
        showActions(for: filteredContainers[indexPath.row])
    }
}

private enum Hotd0gBackupManifest {
    private static var manifestURL: URL? {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        return docs
            .appendingPathComponent("Hotd0gBackups", isDirectory: true)
            .appendingPathComponent(".restore_manifest.json")
    }

    static func recordOriginalPath(_ originalPath: String, forBackupFileName backupFileName: String) {
        guard let url = manifestURL else { return }
        var map = loadMap()
        map[backupFileName] = originalPath
        saveMap(map, to: url)
    }

    static func originalPath(forBackupFileName backupFileName: String) -> String? {
        loadMap()[backupFileName]
    }

    static func renameKey(from oldName: String, to newName: String) {
        guard let url = manifestURL else { return }
        var map = loadMap()
        if let orig = map.removeValue(forKey: oldName) {
            map[newName] = orig
        }
        saveMap(map, to: url)
    }

    static func removeKey(_ backupFileName: String) {
        guard let url = manifestURL else { return }
        var map = loadMap()
        map.removeValue(forKey: backupFileName)
        saveMap(map, to: url)
    }

    private static func loadMap() -> [String: String] {
        guard let url = manifestURL,
              let data = try? Data(contentsOf: url),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: String] else {
            return [:]
        }
        return dict
    }

    private static func saveMap(_ map: [String: String], to url: URL) {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONSerialization.data(withJSONObject: map, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: url, options: .atomic)
        } catch {
            // Игнорируем ошибку записи манифеста, чтобы не блокировать основной бэкап
        }
    }
}

private struct BackupFileEntry {
    let fileName: String
    let fileURL: URL
    let size: Int64
    let modifiedDate: Date
    let originalPath: String?

    var originalFileName: String {
        if let orig = originalPath, !(orig as NSString).lastPathComponent.isEmpty {
            return (orig as NSString).lastPathComponent
        }
        // Отбрасываем префикс вида YYYYMMDD_HHMMSS_
        let parts = fileName.split(separator: "_", maxSplits: 2, omittingEmptySubsequences: false)
        if parts.count == 3, parts[0].count == 8, parts[1].count == 6 {
            return String(parts[2])
        }
        return fileName
    }
}

final class BackupRestoreViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let infoLabel = UILabel()
    private var items: [BackupFileEntry] = []

    private var backupsDirectoryURL: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Hotd0gBackups", isDirectory: true)
    }

    @objc private func onDeleteAllTapped() {
        guard !items.isEmpty else { return }
        confirmDeleteAllBackups()
    }

    private func confirmDeleteAllBackups() {
        let alert = UIAlertController(
            title: "Удалить все резервные копии?",
            message: "Будет удалено файлов: \(items.count) из Hotd0gBackups. Это действие нельзя отменить.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Удалить все", style: .destructive) { [weak self] _ in
            self?.performDeleteAllBackups()
        })
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        present(alert, animated: true)
    }

    private func performDeleteAllBackups() {
        let fm = FileManager.default
        guard let dirURL = backupsDirectoryURL else { return }

        var deletedCount = 0
        var lastError: Error?

        for entry in items {
            do {
                try fm.removeItem(at: entry.fileURL)
                deletedCount += 1
            } catch {
                lastError = error
            }
        }

        let manifestURL = dirURL.appendingPathComponent(".restore_manifest.json")
        if fm.fileExists(atPath: manifestURL.path) {
            try? fm.removeItem(at: manifestURL)
        }

        reloadBackups()

        if let err = lastError {
            showAlert(
                title: "Удалено частично",
                message: "Удалено файлов: \(deletedCount).\nОшибка: \(err.localizedDescription)"
            )
        } else {
            showAlert(
                title: "Все бэкапы удалены",
                message: "Удалено файлов: \(deletedCount)."
            )
        }
    }


    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Резервные копии"
        view.backgroundColor = ToolboxTheme.background
        view.overrideUserInterfaceStyle = .dark

        let deleteAllButton = UIBarButtonItem(
        image: UIImage(systemName: "trash"),
        style: .plain,
        target: self,
        action: #selector(onDeleteAllTapped)
        )
        deleteAllButton.tintColor = .systemRed

        let refreshButton = UIBarButtonItem(
            barButtonSystemItem: .refresh,
            target: self,
            action: #selector(onRefreshTapped)
        )

        navigationItem.rightBarButtonItems = [refreshButton, deleteAllButton]


        infoLabel.translatesAutoresizingMaskIntoConstraints = false
        infoLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        infoLabel.textColor = ToolboxTheme.accentOrange
        infoLabel.backgroundColor = ToolboxTheme.cardSurface
        infoLabel.numberOfLines = 2

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = ToolboxTheme.background
        tableView.separatorColor = UIColor(white: 0.2, alpha: 1)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "BackupCell")

        view.addSubview(infoLabel)
        view.addSubview(tableView)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            infoLabel.topAnchor.constraint(equalTo: guide.topAnchor, constant: 6),
            infoLabel.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 12),
            infoLabel.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -12),

            tableView.topAnchor.constraint(equalTo: infoLabel.bottomAnchor, constant: 6),
            tableView.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: guide.bottomAnchor)
        ])

        reloadBackups()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reloadBackups()
    }

    @objc private func onRefreshTapped() {
        reloadBackups()
    }

    private func reloadBackups() {
        let fm = FileManager.default
        guard let dirURL = backupsDirectoryURL else {
            items = []
            infoLabel.text = "Папка Hotd0gBackups недоступна"
            tableView.reloadData()
            return
        }

        do {
            try fm.createDirectory(at: dirURL, withIntermediateDirectories: true)
            let urls = try fm.contentsOfDirectory(
                at: dirURL,
                includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey],
                options: [.skipsHiddenFiles]
            )

            var parsed: [BackupFileEntry] = []
            for url in urls {
                let vals = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey])
                if vals?.isDirectory == true { continue }
                let name = url.lastPathComponent
                let size = Int64(vals?.fileSize ?? 0)
                let date = vals?.contentModificationDate ?? Date.distantPast
                let origPath = Hotd0gBackupManifest.originalPath(forBackupFileName: name)
                parsed.append(
                    BackupFileEntry(
                        fileName: name,
                        fileURL: url,
                        size: size,
                        modifiedDate: date,
                        originalPath: origPath
                    )
                )
            }

            items = parsed.sorted { $0.modifiedDate > $1.modifiedDate }
            infoLabel.text = "Hotd0gBackups: \(items.count) файл(ов)\n\(dirURL.path)"
            navigationItem.rightBarButtonItems?.last?.isEnabled = !items.isEmpty
        } catch {
            items = []
            infoLabel.text = "Ошибка чтения Hotd0gBackups: \(error.localizedDescription)"
            navigationItem.rightBarButtonItems?.last?.isEnabled = false
        }

        tableView.reloadData()
    }

    private func presentActions(for entry: BackupFileEntry) {
        let origInfo = entry.originalPath ?? "Исходный путь не записан"
        let sheet = UIAlertController(
            title: entry.fileName,
            message: "\(entry.size) Б\nИсточник: \(origInfo)",
            preferredStyle: .actionSheet
        )

        sheet.addAction(UIAlertAction(title: "Восстановить в исходную папку", style: .default) { [weak self] _ in
            self?.restoreEntry(entry)
        })

        sheet.addAction(UIAlertAction(title: "Переместить", style: .default) { [weak self] _ in
            self?.promptMoveEntry(entry)
        })

        sheet.addAction(UIAlertAction(title: "Копировать путь", style: .default) { [weak self] _ in
            self?.copyPath(for: entry)
        })

        sheet.addAction(UIAlertAction(title: "Удалить", style: .destructive) { [weak self] _ in
            self?.confirmDeleteEntry(entry)
        })

        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))

        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func restoreEntry(_ entry: BackupFileEntry) {
        if let originalPath = entry.originalPath, !originalPath.isEmpty {
            performRestore(entry: entry, targetFilePath: originalPath)
        } else {
            let alert = UIAlertController(
                title: "Укажите путь восстановления",
                message: "Исходный путь не сохранён. Введите полный путь файла назначения:",
                preferredStyle: .alert
            )
            let docsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.path ?? ""
            let defaultDest = (docsPath as NSString).appendingPathComponent(entry.originalFileName)
            alert.addTextField { tf in
                tf.text = defaultDest
                tf.autocapitalizationType = .none
                tf.autocorrectionType = .no
            }
            alert.addAction(UIAlertAction(title: "Восстановить", style: .default) { [weak self] _ in
                guard let path = alert.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !path.isEmpty else { return }
                self?.performRestore(entry: entry, targetFilePath: path)
            })
            alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            present(alert, animated: true)
        }
    }

    private func performRestore(entry: BackupFileEntry, targetFilePath: String) {
        let fm = FileManager.default
        do {
            let data = try Data(contentsOf: entry.fileURL)
            let targetURL = URL(fileURLWithPath: targetFilePath)
            try fm.createDirectory(at: targetURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: targetURL, options: .atomic)
            showAlert(
                title: "Файл восстановлен",
                message: "Записано \(data.count) Б в:\n\(targetFilePath)"
            )
        } catch {
            // Если исходный путь недоступен из-за песочницы/прав, предлагаем сохранить в App Documents
            let fallbackAlert = UIAlertController(
                title: "Не удалось записать по пути",
                message: "\(error.localizedDescription)\n\nСохранить восстановленный файл в корень App Documents?",
                preferredStyle: .alert
            )
            fallbackAlert.addAction(UIAlertAction(title: "В App Documents", style: .default) { [weak self] _ in
                guard let self = self,
                      let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
                let safeDest = docs.appendingPathComponent(entry.originalFileName)
                do {
                    let data = try Data(contentsOf: entry.fileURL)
                    try data.write(to: safeDest, options: .atomic)
                    self.showAlert(title: "Сохранено в Documents", message: safeDest.path)
                } catch {
                    self.showAlert(title: "Ошибка", message: error.localizedDescription)
                }
            })

            fallbackAlert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            present(fallbackAlert, animated: true)
        }
    }

    private func promptMoveEntry(_ entry: BackupFileEntry) {
        let docsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.path ?? ""
        let alert = UIAlertController(
            title: "Переместить бэкап",
            message: "Введите путь папки назначения:",
            preferredStyle: .alert
        )
        alert.addTextField { tf in
            tf.text = docsPath
            tf.autocapitalizationType = .none
            tf.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: "Переместить", style: .default) { [weak self] _ in
            guard let self = self,
                  let dirStr = alert.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !dirStr.isEmpty else { return }
            self.performMove(entry: entry, toDirectory: dirStr)
        })
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        present(alert, animated: true)
    }

    private func performMove(entry: BackupFileEntry, toDirectory dirPath: String) {
        let fm = FileManager.default
        let destDirURL = URL(fileURLWithPath: dirPath, isDirectory: true)
        let destFileURL = destDirURL.appendingPathComponent(entry.fileName)

        do {
            try fm.createDirectory(at: destDirURL, withIntermediateDirectories: true)
            if fm.fileExists(atPath: destFileURL.path) {
                try fm.removeItem(at: destFileURL)
            }
            try fm.moveItem(at: entry.fileURL, to: destFileURL)

            if destDirURL.standardizedFileURL == backupsDirectoryURL?.standardizedFileURL {
                Hotd0gBackupManifest.renameKey(from: entry.fileName, to: destFileURL.lastPathComponent)
            } else {
                Hotd0gBackupManifest.removeKey(entry.fileName)
            }

            reloadBackups()
            showAlert(title: "Перемещено", message: "Новый путь:\n\(destFileURL.path)")
        } catch {
            showAlert(title: "Ошибка перемещения", message: error.localizedDescription)
        }
    }

    private func copyPath(for entry: BackupFileEntry) {
        UIPasteboard.general.string = entry.fileURL.path
        showAlert(title: "Путь скопирован", message: entry.fileURL.path)
    }

    private func confirmDeleteEntry(_ entry: BackupFileEntry) {
        let alert = UIAlertController(
            title: "Удалить резервную копию?",
            message: entry.fileName,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Удалить", style: .destructive) { [weak self] _ in
            self?.performDelete(entry: entry)
        })
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        present(alert, animated: true)
    }

    private func performDelete(entry: BackupFileEntry) {
        do {
            try FileManager.default.removeItem(at: entry.fileURL)
            Hotd0gBackupManifest.removeKey(entry.fileName)
            reloadBackups()
            showAlert(title: "Удалено", message: "Файл удалён:\n\(entry.fileName)")
        } catch {
            showAlert(title: "Ошибка удаления", message: error.localizedDescription)
        }
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "BackupCell", for: indexPath)
        let entry = items[indexPath.row]
        var config = cell.defaultContentConfiguration()
        config.text = entry.fileName
        config.textProperties.color = ToolboxTheme.textPrimary
        config.textProperties.font = .monospacedSystemFont(ofSize: 13, weight: .medium)

        let srcLabel = entry.originalPath ?? "путь не задан"
        config.secondaryText = "\(entry.size) Б • \(srcLabel)"
        config.secondaryTextProperties.color = .secondaryLabel
        config.secondaryTextProperties.font = .monospacedSystemFont(ofSize: 11, weight: .regular)

        config.image = UIImage(systemName: "doc.badge.clock")
        config.imageProperties.tintColor = ToolboxTheme.accentOrange

        cell.contentConfiguration = config
        cell.backgroundColor = ToolboxTheme.cardSurface
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        presentActions(for: items[indexPath.row])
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
