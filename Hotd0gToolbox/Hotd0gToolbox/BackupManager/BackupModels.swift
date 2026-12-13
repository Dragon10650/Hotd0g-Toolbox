import Foundation

struct BackupItemManifest: Codable {
    let originalPath: String
    let backupFileName: String
    let sha256: String
}

struct BackupRecord: Identifiable, Codable {
    let id: UUID
    let label: String
    let createdAt: Date
    let folderName: String
    let items: [BackupItemManifest]
}

final class BackupService {
    static let shared = BackupService()
    private let fm = FileManager.default
    private init() {}

    private var backupsRoot: URL {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("Hotd0gBackups", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func createBackup(for urls: [URL], label: String) throws -> BackupRecord {
        let id = UUID()
        let folderName = id.uuidString
        let targetDir = backupsRoot.appendingPathComponent(folderName, isDirectory: true)
        try fm.createDirectory(at: targetDir, withIntermediateDirectories: true)

        var manifests: [BackupItemManifest] = []
        for (idx, srcURL) in urls.enumerated() where fm.fileExists(atPath: srcURL.path) {
            let safeName = "\(idx)_\(srcURL.lastPathComponent)"
            let dstURL = targetDir.appendingPathComponent(safeName)
            try fm.copyItem(at: srcURL, to: dstURL)
            let hash = try IntegrityVerifier.sha256Hex(for: dstURL)
            manifests.append(BackupItemManifest(originalPath: srcURL.path, backupFileName: safeName, sha256: hash))
        }

        let record = BackupRecord(id: id, label: label, createdAt: Date(), folderName: folderName, items: manifests)
        let manifestURL = targetDir.appendingPathComponent("manifest.json")
        let encoded = try JSONEncoder().encode(record)
        try encoded.write(to: manifestURL, options: .atomic)
        return record
    }

    func listBackups() -> [BackupRecord] {
        guard let dirs = try? fm.contentsOfDirectory(at: backupsRoot, includingPropertiesForKeys: nil) else {
            return []
        }
        return dirs.compactMap { dir in
            let manifestURL = dir.appendingPathComponent("manifest.json")
            guard let data = try? Data(contentsOf: manifestURL) else { return nil }
            return try? JSONDecoder().decode(BackupRecord.self, from: data)
        }.sorted { $0.createdAt > $1.createdAt }
    }

    func restoreBackup(id: UUID) throws -> Int {
        let dir = backupsRoot.appendingPathComponent(id.uuidString, isDirectory: true)
        let manifestURL = dir.appendingPathComponent("manifest.json")
        guard fm.fileExists(atPath: manifestURL.path) else {
            throw AppError.fileNotFound(path: manifestURL.path)
        }
        let data = try Data(contentsOf: manifestURL)
        let record = try JSONDecoder().decode(BackupRecord.self, from: data)

        var restoredCount = 0
        for item in record.items {
            let backupFile = dir.appendingPathComponent(item.backupFileName)
            guard fm.fileExists(atPath: backupFile.path) else { continue }
            _ = try IntegrityVerifier.verifyFile(backupFile, expectedSHA256: item.sha256)
            try SafetyGuardService.shared.validateSafeWrite(to: item.originalPath)
            let origURL = URL(fileURLWithPath: item.originalPath)
            if fm.fileExists(atPath: origURL.path) {
                try fm.removeItem(at: origURL)
            }
            try fm.copyItem(at: backupFile, to: origURL)
            restoredCount += 1
        }
        return restoredCount
    }
}