import Foundation
import UIKit

enum ModuleAvailability: String, Codable {
    case ready = "Доступен"
    case limited = "Ограничен"
    case blocked = "Недоступен"
}

struct Hotd0gDirectoryAccess: Identifiable {
    let id = UUID()
    let title: String
    let path: String
    let canRead: Bool
    let canWrite: Bool
}

struct CompatibilityReport {
    let osVersion: String
    let architecture: String
    let deviceModel: String
    let exploitLinked: Bool
    let exploitActive: Bool
    let directories: [Hotd0gDirectoryAccess]
    let warnings: [String]
}

final class Hotd0gEngine {
    static let shared = Hotd0gEngine()

    private(set) var isExploitActive: Bool = false
    private(set) var lastInitializationMessage: String = "Не инициализировано"

    private let grantQueue = DispatchQueue(label: "com.hotd0gtoolbox.engine.grants")
    private var grantedSessionPaths = Set<String>()
    private var deniedSessionPaths = Set<String>()

    private init() {}

    var architectureName: String {
        #if arch(arm64)
        return "arm64 / arm64e"
        #elseif arch(x86_64)
        return "x86_64 (Simulator)"
        #else
        return "unknown"
        #endif
    }

    var osVersionString: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "iOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }

    private func canonicalPath(_ rawPath: String) -> String {
        let trimmed = (rawPath as NSString).standardizingPath
        if trimmed == "/var/mobile" { return "/private/var/mobile" }
        if trimmed.hasPrefix("/var/mobile/") { return "/private" + trimmed }
        if trimmed == "/var/containers" { return "/private/var/containers" }
        if trimmed.hasPrefix("/var/containers/") { return "/private" + trimmed }
        return trimmed
    }

    private func isHardDeniedPath(_ path: String) -> Bool {
        path.hasSuffix("/.com.apple.mobile_container_manager.metadata.plist")
            || path == "/private/var/containers/Bundle/Application"
            || path == "/var/containers/Bundle/Application"
    }

    private func isReadableOrListable(_ status: [String: Any]) -> Bool {
        let readable = ((status["readable"] as? NSNumber)?.intValue ?? 0) != 0
        let listable = ((status["listable"] as? NSNumber)?.intValue ?? 0) != 0
        return readable || listable
    }

    func resetGrantCache() {
        grantQueue.sync {
            grantedSessionPaths.removeAll()
            deniedSessionPaths.removeAll()
        }
    }

    @discardableResult
    func initializeEngine() -> Result<String, AppError> {
        guard Hotd0gExploitShim.isHotd0gSymbolAvailable() else {
            isExploitActive = false
            let detail = "Символы hd_connect / hd_grant не слинкованы. Проверьте Hotd0gShim.m в Hotd0gEngine/Upstream."
            lastInitializationMessage = "Безопасный режим: \(detail)"
            return .failure(.exploitUnavailable(reason: detail))
        }

        let info = connectHotd0g()
        if let err = info["error"] as? String, !err.isEmpty {
            isExploitActive = false
            lastInitializationMessage = "Безопасный режим: hd_connect вернул ошибку (\(err))"
            return .failure(.exploitUnavailable(reason: err))
        }

        isExploitActive = true
        lastInitializationMessage = "Hotd0g готов (\(osVersionString))"
        return .success(lastInitializationMessage)
    }

    func candidateDirectories() -> [Hotd0gDirectoryAccess] {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first?.path ?? ""
        let lib = fm.urls(for: .libraryDirectory, in: .userDomainMask).first?.path ?? ""
        let tmp = NSTemporaryDirectory()

        let targets: [(String, String)] = [
            ("App Documents", docs),
            ("App Library", lib),
            ("App Temp", tmp),
            ("Mobile Root (/private/var/mobile)", "/private/var/mobile"),
            ("Mobile Containers", "/private/var/mobile/Containers/Data/Application"),
            ("Mobile Library", "/private/var/mobile/Library"),
            ("PosterBoard Container", "/private/var/mobile/Containers/Data/Application")
        ]

        return targets.map { title, path in
            let cPath = canonicalPath(path)
            let r = Hotd0gExploitShim.canAccessDirectoryPath(cPath, writable: false)
            let w = Hotd0gExploitShim.canAccessDirectoryPath(cPath, writable: true)
            return Hotd0gDirectoryAccess(title: title, path: cPath, canRead: r, canWrite: w)
        }
    }

    func generateCompatibilityReport() -> CompatibilityReport {
        var warnings: [String] = []
        let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        if major < 15 {
            warnings.append("Версия iOS ниже 15.0: заявленный диапазон Hotd0g — iOS 15.0–27.3 RC.")
        }
        if !Hotd0gExploitShim.isExternalExploitLinked() {
            warnings.append("Внешний код lostfnm/hotd0g не слинкован: операции ограничены доступными путями песочницы.")
        }
        warnings.append("Keychain, TCC и системные бинарные разделы недоступны без jailbreak.")

        return CompatibilityReport(
            osVersion: osVersionString,
            architecture: architectureName,
            deviceModel: UIDevice.current.model,
            exploitLinked: Hotd0gExploitShim.isExternalExploitLinked(),
            exploitActive: isExploitActive,
            directories: candidateDirectories(),
            warnings: warnings
        )
    }

    func configureLogger(_ onLine: @escaping (String) -> Void) {
        Hotd0gExploitShim.setLogHandler { line in
            DispatchQueue.main.async {
                onLine(line)
            }
        }
    }

    func connectHotd0g() -> [String: Any] {
        resetGrantCache()
        let info = (Hotd0gExploitShim.connect() as? [String: Any]) ?? [:]
        let hasError = info["error"] != nil
        isExploitActive = Hotd0gExploitShim.isHotd0gSymbolAvailable() && !hasError
        lastInitializationMessage = hasError
            ? "hd_connect: \(info["error"] ?? "ошибка")"
            : "hd_connect выполнен (\(osVersionString))"
        return info
    }

    private func isAncestorReadOnlyBlocked(_ path: String, requireWritable: Bool) -> Bool {
    guard requireWritable else { return false }
    let parentData = "/private/var/mobile/Containers/Data"
    return path == parentData || path.hasPrefix(parentData + "/")
}

func grantAccess(
    path: String,
    route: Hotd0gGrantRoute,
    requireWritable: Bool = false
) -> [String: Any] {
    let cPath = canonicalPath(path)
    if isHardDeniedPath(cPath) {
        return ["ok": 0, "errnoValue": 1, "stage": "hard-denied", "path": cPath]
    }

    let beforeStatus = inspectPath(cPath)
    let beforeReadable = isReadableOrListable(beforeStatus)
    let beforeWritable = ((beforeStatus["writable"] as? NSNumber)?.intValue ?? 0) != 0

    // Если нужен RW, не выходим досрочно на R:1/W:0
    if beforeReadable && (!requireWritable || beforeWritable) {
        grantQueue.sync { grantedSessionPaths.insert(cPath) }
        return ["ok": 1, "alreadyAccessible": true, "resolvedPath": cPath, "after": beforeStatus]
    }

    if !requireWritable && !isAncestorReadOnlyBlocked(cPath, requireWritable: false) {
        let cached: (granted: Bool, denied: Bool) = grantQueue.sync {
            (grantedSessionPaths.contains(cPath), deniedSessionPaths.contains(cPath))
        }
        if cached.granted {
            return ["ok": 1, "cached": true, "resolvedPath": cPath, "after": beforeStatus]
        }
        if cached.denied {
            return ["ok": 0, "errnoValue": 1, "cached": true, "stage": "session-denied", "path": cPath]
        }
    }

    // Для контейнеров приложений сначала пробуем целевой путь, а не родительский Data
    if cPath == "/private/var/mobile/Containers/Data" && requireWritable {
        let appDataPath = "/private/var/mobile/Containers/Data/Application"
        _ = Hotd0gExploitShim.grantAccess(forPath: appDataPath, route: route)
    }

    var res = (Hotd0gExploitShim.grantAccess(forPath: cPath, route: route) as? [String: Any]) ?? [:]
    let afterStatus = inspectPath(cPath)
    let afterReadable = isReadableOrListable(afterStatus)
    let afterWritable = ((afterStatus["writable"] as? NSNumber)?.intValue ?? 0) != 0

    if afterReadable && (!requireWritable || afterWritable) {
        grantQueue.sync {
            deniedSessionPaths.remove(cPath)
            grantedSessionPaths.insert(cPath)
        }
        res["ok"] = 1
    } else if !afterReadable && !requireWritable {
        let errnoVal = (res["errnoValue"] as? NSNumber)?.intValue ?? 0
        let stage = (res["stage"] as? String) ?? ""
        if errnoVal == 1 || stage == "refused" {
            grantQueue.sync { deniedSessionPaths.insert(cPath) }
        }
    }

    return res
}
    
    func openDirectoryDiagnostics(path: String, route: Hotd0gGrantRoute) -> [String: Any] {
    let cPath = canonicalPath(path)
    let before = inspectPath(cPath)
    if isReadableOrListable(before) {
        return ["ok": true, "stage": "already-open", "path": cPath, "status": before]
    }

    grantQueue.sync {
        deniedSessionPaths.remove(cPath)
    }

    let grantRes = grantAccess(path: cPath, route: route)
    let after = inspectPath(cPath)
    let listRes = isReadableOrListable(after) ? listHotd0gPath(cPath) : [:]
    let entriesCount = (listRes["entries"] as? [[String: Any]])?.count ?? -1

    return [
        "ok": isReadableOrListable(after),
        "path": cPath,
        "beforeErrno": before["errnoValue"] ?? -1,
        "afterErrno": after["errnoValue"] ?? -1,
        "grant": grantRes,
        "entriesCount": entriesCount
    ]
}

    @discardableResult
    func ensureAccess(path: String, preferredRoute: Hotd0gGrantRoute, force: Bool = false) -> Bool {
        let cPath = canonicalPath(path)
        if isHardDeniedPath(cPath) { return false }

        if force {
            grantQueue.sync {
                grantedSessionPaths.remove(cPath)
                deniedSessionPaths.remove(cPath)
            }
        }

        let cached: (granted: Bool, denied: Bool) = grantQueue.sync {
            (grantedSessionPaths.contains(cPath), deniedSessionPaths.contains(cPath))
        }
        if !force {
            if cached.granted { return true }
            if cached.denied { return false }
        }

        if isReadableOrListable(inspectPath(cPath)) {
            grantQueue.sync { grantedSessionPaths.insert(cPath) }
            return true
        }

        let res = grantAccess(path: cPath, route: preferredRoute)
        let ok = ((res["ok"] as? NSNumber)?.intValue ?? 0) != 0
        if ok || isReadableOrListable(inspectPath(cPath)) {
            grantQueue.sync { grantedSessionPaths.insert(cPath) }
            return true
        }

        return false
    }

    func inspectPath(_ path: String) -> [String: Any] {
        let cPath = canonicalPath(path)
        return (Hotd0gExploitShim.status(forPath: cPath) as? [String: Any]) ?? [:]
    }

    func listHotd0gPath(_ path: String) -> [String: Any] {
        let cPath = canonicalPath(path)
        return (Hotd0gExploitShim.listDirectory(atPath: cPath) as? [String: Any]) ?? [:]
    }

    func readHotd0gFile(_ path: String, offset: UInt64 = 0, maxBytes: UInt64 = 65536) -> [String: Any] {
        let cPath = canonicalPath(path)
        if isHardDeniedPath(cPath) {
            return ["ok": 0, "errnoValue": 1, "size": 0, "path": cPath]
        }
        return (Hotd0gExploitShim.readFile(atPath: cPath, offset: offset, maxBytes: maxBytes) as? [String: Any]) ?? [:]
    }

    func fetchIdentity() -> [String: Any] {
        (Hotd0gExploitShim.identity() as? [String: Any]) ?? [:]
    }
}
