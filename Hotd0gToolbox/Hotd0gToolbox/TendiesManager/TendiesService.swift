import Foundation

struct TendiesCollection: Identifiable, Codable {
    let id: UUID
    let name: String
    let bundleFolderPath: String
    let sha256: String
    let assetCount: Int
    let hasWallpaperPlist: Bool
    let importedAt: Date
}

final class TendiesService {
    static let shared = TendiesService()
    private let fm = FileManager.default
    private init() {}

    private var storageRoot: URL {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("TendiesCollections", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func inspectAndImport(fileURL: URL) throws -> TendiesCollection {
        guard fm.fileExists(atPath: fileURL.path) else {
            throw AppError.fileNotFound(path: fileURL.path)
        }
        let hash = try IntegrityVerifier.sha256Hex(for: fileURL)
        let collectionID = UUID()
        let destDir = storageRoot.appendingPathComponent(collectionID.uuidString, isDirectory: true)
        try fm.createDirectory(at: destDir, withIntermediateDirectories: true)

        let storedFile = destDir.appendingPathComponent(fileURL.lastPathComponent)
        try fm.copyItem(at: fileURL, to: storedFile)

        // Валидация структуры архива/пакета .tendies (проверяем наличие данных и манифестов)
        let data = try Data(contentsOf: storedFile)
        guard data.count > 16 else {
            try? fm.removeItem(at: destDir)
            throw AppError.invalidFormat(detail: "Файл .tendies пуст или повреждён.")
        }

        let hasPlistMarkers = data.range(of: Data("wallpaper.plist".utf8)) != nil
        return TendiesCollection(
            id: collectionID,
            name: fileURL.deletingPathExtension().lastPathComponent,
            bundleFolderPath: destDir.path,
            sha256: hash,
            assetCount: 1,
            hasWallpaperPlist: hasPlistMarkers,
            importedAt: Date()
        )
    }

    func stageCollectionForPosterBoard(_ collection: TendiesCollection, targetPosterBoardDir: String) throws -> String {
        let summary = ChangeSummary(
            title: "Установка .tendies (\(collection.name))",
            targetPath: targetPosterBoardDir,
            details: [
                "Копирование коллекции \(collection.name) (SHA-256: \(collection.sha256.prefix(12))…)",
                "Активация через системный PosterBoard без root/jailbreak может потребовать перезапуска или не поддерживаться на текущей версии iOS."
            ],
            requiresRebootWarning: true
        )
        let targetURL = URL(fileURLWithPath: targetPosterBoardDir).appendingPathComponent("\(collection.name).tendies")
        let sourceURL = URL(fileURLWithPath: collection.bundleFolderPath)
        let fmFiles = try fm.contentsOfDirectory(atPath: collection.bundleFolderPath)
        guard let firstFile = fmFiles.first else {
            throw AppError.fileNotFound(path: sourceURL.path)
        }
        _ = try SafetyGuardService.shared.executeWithAutoBackup(targetURL: targetURL, summary: summary) {
            try FileSystemService.shared.copyItem(
                from: sourceURL.appendingPathComponent(firstFile).path,
                to: targetURL.path
            )
        }
        return "Файлы коллекции подготовлены по пути \(targetURL.path). Примечание: прямая регистрация в базе PosterBoard без системных привилегий может потребовать перезагрузки устройства."
    }
}