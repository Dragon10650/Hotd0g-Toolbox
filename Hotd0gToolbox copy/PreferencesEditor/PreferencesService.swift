import Foundation

final class PreferencesService {
    static let shared = PreferencesService()
    private let fm = FileManager.default
    private init() {}

    func readPlistDictionary(at url: URL) throws -> [String: Any] {
        guard Hotd0gExploitShim.canAccessDirectoryPath(url.path, writable: false) else {
            throw AppError.permissionDenied(path: url.path)
        }
        let data = try Data(contentsOf: url)
        var format = PropertyListSerialization.PropertyListFormat.xml
        let raw = try PropertyListSerialization.propertyList(from: data, options: [], format: &format)
        guard let dict = raw as? [String: Any] else {
            throw AppError.invalidFormat(detail: "Корневой элемент plist не является словарём.")
        }
        return dict
    }

    func writePlistDictionary(_ dict: [String: Any], to url: URL, summaryTitle: String = "Сохранение plist") throws {
        let summary = ChangeSummary(
            title: summaryTitle,
            targetPath: url.path,
            details: ["Запись \(dict.count) ключей в XML Property List"],
            requiresRebootWarning: false
        )
        let data = try PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)
        _ = try SafetyGuardService.shared.executeWithAutoBackup(targetURL: url, summary: summary) {
            try data.write(to: url, options: .atomic)
        }
    }
}