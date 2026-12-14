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

    @discardableResult
    func initializeEngine() -> Result<String, AppError> {
        let selWithError = NSSelectorFromString("initializeAccessWithError:")
        let selNoArgs = NSSelectorFromString("initializeAccess")

        var ok = false
        var errorDetail = "Неизвестная ошибка инициализации"

        if Hotd0gExploitShim.responds(to: selWithError) {
            var nsError: NSError?
            let imp = Hotd0gExploitShim.method(for: selWithError)
            typealias FnWithError = @convention(c) (AnyClass, Selector, AutoreleasingUnsafeMutablePointer<NSError?>?) -> ObjCBool
            let fn = unsafeBitCast(imp, to: FnWithError.self)
            ok = fn(Hotd0gExploitShim.self, selWithError, &nsError).boolValue
            if let desc = nsError?.localizedDescription {
                errorDetail = desc
            }
        } else if Hotd0gExploitShim.responds(to: selNoArgs) {
            let imp = Hotd0gExploitShim.method(for: selNoArgs)
            typealias FnNoArgs = @convention(c) (AnyClass, Selector) -> ObjCBool
            let fn = unsafeBitCast(imp, to: FnNoArgs.self)
            ok = fn(Hotd0gExploitShim.self, selNoArgs).boolValue
            if !ok {
                errorDetail = "initializeAccess вернул false"
            }
        } else {
            errorDetail = "Метод initializeAccess не найден в Hotd0gExploitShim"
        }

        isExploitActive = ok

        if ok {
            lastInitializationMessage = "Hotd0g активирован на \(osVersionString)"
            return .success(lastInitializationMessage)
        } else {
            lastInitializationMessage = "Безопасный режим: \(errorDetail)"
            return .failure(.exploitUnavailable(reason: errorDetail))
        }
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
            let r = Hotd0gExploitShim.canAccessDirectoryPath(path, writable: false)
            let w = Hotd0gExploitShim.canAccessDirectoryPath(path, writable: true)
            return Hotd0gDirectoryAccess(title: title, path: path, canRead: r, canWrite: w)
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
    let info = (Hotd0gExploitShim.connect() as? [String: Any]) ?? [:]
    let hasError = info["error"] != nil
    isExploitActive = Hotd0gExploitShim.isHotd0gSymbolAvailable() && !hasError
    lastInitializationMessage = hasError
        ? "hd_connect: \(info["error"] ?? "ошибка")"
        : "hd_connect выполнен (\(osVersionString))"
    return info
}

func grantAccess(path: String, route: Hotd0gGrantRoute) -> [String: Any] {
    (Hotd0gExploitShim.grantAccess(forPath: path, route: route) as? [String: Any]) ?? [:]
}

func inspectPath(_ path: String) -> [String: Any] {
    (Hotd0gExploitShim.status(forPath: path) as? [String: Any]) ?? [:]
}

func listHotd0gPath(_ path: String) -> [String: Any] {
    (Hotd0gExploitShim.listDirectory(atPath: path) as? [String: Any]) ?? [:]
}

func readHotd0gFile(_ path: String, offset: UInt64 = 0, maxBytes: UInt64 = 65536) -> [String: Any] {
    (Hotd0gExploitShim.readFile(atPath: path, offset: offset, maxBytes: maxBytes) as? [String: Any]) ?? [:]
}

func fetchIdentity() -> [String: Any] {
    (Hotd0gExploitShim.identity() as? [String: Any]) ?? [:]
}
}
