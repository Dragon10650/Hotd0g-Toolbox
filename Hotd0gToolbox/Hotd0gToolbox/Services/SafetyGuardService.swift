import Foundation

struct ChangeSummary {
    let title: String
    let targetPath: String
    let details: [String]
    let requiresRebootWarning: Bool
}

final class SafetyGuardService {
    static let shared = SafetyGuardService()
    private init() {}

    private let forbiddenPrefixes = [
        "/System",
        "/usr",
        "/bin",
        "/sbin",
        "/private/var/db/SystemKey",
        "/private/var/Keychains"
    ]

    func validateSafeWrite(to path: String) throws {
        for prefix in forbiddenPrefixes where path.hasPrefix(prefix) {
            throw AppError.unsupportedOperation(detail: "Запись в защищённый системный путь \(path) запрещена.")
        }
        guard Hotd0gExploitShim.canAccessDirectoryPath((path as NSString).deletingLastPathComponent, writable: true) else {
            throw AppError.permissionDenied(path: path)
        }
    }

    func executeWithAutoBackup(
        targetURL: URL,
        summary: ChangeSummary,
        writeAction: () throws -> Void
    ) throws -> BackupRecord {
        try validateSafeWrite(to: targetURL.path)
        let backupRecord = try BackupService.shared.createBackup(
            for: [targetURL],
            label: "AutoBackup: \(summary.title)"
        )
        do {
            try writeAction()
            return backupRecord
        } catch {
            _ = try? BackupService.shared.restoreBackup(id: backupRecord.id)
            throw error
        }
    }
}