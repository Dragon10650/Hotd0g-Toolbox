import Foundation

struct AppContainerSummary: Identifiable {
    let id = UUID()
    let name: String
    let rootPath: String
    let documentsPath: String
    let libraryPath: String
    let isAccessible: Bool
}

private func isReadableOrListable(_ status: [String: Any]) -> Bool {
    let readable = ((status["readable"] as? NSNumber)?.intValue ?? 0) != 0
    let listable = ((status["listable"] as? NSNumber)?.intValue ?? 0) != 0
    return readable || listable
}

private func canonicalPath(_ rawPath: String) -> String {
    let trimmed = (rawPath as NSString).standardizingPath
    if trimmed == "/var/mobile" { return "/private/var/mobile" }
    if trimmed.hasPrefix("/var/mobile/") {
        return "/private" + trimmed
    }
    if trimmed == "/var/containers" { return "/private/var/containers" }
    if trimmed.hasPrefix("/var/containers/") {
        return "/private" + trimmed
    }
    return trimmed
}

final class AppDataService {
    static let shared = AppDataService()
    private init() {}

    func discoverContainers() -> [AppContainerSummary] {
        let fm = FileManager.default
        let ownDocs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!.path
        let ownLib = fm.urls(for: .libraryDirectory, in: .userDomainMask).first!.path
        let ownRoot = canonicalPath((ownDocs as NSString).deletingLastPathComponent)

        var result: [AppContainerSummary] = [
            AppContainerSummary(
                name: "Hotd0gToolbox (Own Sandbox)",
                rootPath: ownRoot,
                documentsPath: canonicalPath(ownDocs),
                libraryPath: canonicalPath(ownLib),
                isAccessible: true
            )
        ]

        let containersRoot = "/private/var/mobile/Containers/Data/Application"
        let engine = Hotd0gEngine.shared

        var status = engine.inspectPath(containersRoot)
        if !isReadableOrListable(status) {
            _ = engine.grantAccess(path: containersRoot, route: .bookmark)
            status = engine.inspectPath(containersRoot)
        }

        var rawEntries: [[String: Any]] = []
        if isReadableOrListable(status) {
            let listRes = engine.listHotd0gPath(containersRoot)
            rawEntries = (listRes["entries"] as? [[String: Any]]) ?? []
            Hotd0gLogStore.shared.append("APPDATA list count=\(rawEntries.count) errno=\(listRes["errnoValue"] ?? 0)")
        } else {
            Hotd0gLogStore.shared.append("APPDATA root locked errno=\(status["errnoValue"] ?? 1)")
            return result
        }

        let displayNamesByBundleID = loadInstalledAppNames(engine: engine)
        var seenPaths = Set([ownRoot])

        for dict in rawEntries {
            let uuid = (dict["name"] as? String) ?? ""
            guard !uuid.isEmpty, !uuid.hasPrefix(".") else { continue }

            let rawPath = (dict["path"] as? String) ?? ((containersRoot as NSString).appendingPathComponent(uuid))
            let cPath = canonicalPath(rawPath)

            // Строго только контейнеры внутри Data/Application (без самого корня и внешних путей)
            guard cPath.hasPrefix(containersRoot + "/"), cPath != containersRoot else { continue }
            guard seenPaths.insert(cPath).inserted else { continue }

            let resolvedName = resolveAppName(
                containerPath: cPath,
                uuid: uuid,
                engine: engine,
                namesByBundleID: displayNamesByBundleID
            )

            let readable = ((dict["readable"] as? NSNumber)?.intValue ?? 0) != 0
            result.append(
                AppContainerSummary(
                    name: resolvedName,
                    rootPath: cPath,
                    documentsPath: (cPath as NSString).appendingPathComponent("Documents"),
                    libraryPath: (cPath as NSString).appendingPathComponent("Library"),
                    isAccessible: readable
                )
            )
        }

        return result.sorted { lhs, rhs in
            if lhs.rootPath == ownRoot { return true }
            if rhs.rootPath == ownRoot { return false }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private func readPlistData(at path: String, engine: Hotd0gEngine) -> Data? {
        if let data = try? Data(contentsOf: URL(fileURLWithPath: path)), !data.isEmpty {
            return data
        }
        let readRes = engine.readHotd0gFile(path, offset: 0, maxBytes: 1_048_576)
        let ok = ((readRes["ok"] as? NSNumber)?.intValue ?? 0) != 0
        guard ok else { return nil }
        if let data = readRes["data"] as? Data, !data.isEmpty {
            return data
        }
        if let str = readRes["data"] as? String {
            return str.data(using: .utf8)
        }
        return nil
    }

    private func parsePlistDictionary(data: Data) -> [String: Any]? {
        if let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            return plist
        }
        return nil
    }

    private var diagMetaHit = 0
    private var diagMapHit = 0
    private var diagOverrideHit = 0
    private var diagLoggedFirstRead = false

    private func metadataBundleID(containerPath: String, engine: Hotd0gEngine) -> String? {
        let metaPath = (containerPath as NSString)
            .appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")

        let readRes = engine.readHotd0gFile(metaPath, offset: 0, maxBytes: 65536)
        if !diagLoggedFirstRead {
            diagLoggedFirstRead = true
            Hotd0gLogStore.shared.append("META sample path=\(metaPath) res=\(readRes)")
        }

        let data: Data?
        if let fmData = try? Data(contentsOf: URL(fileURLWithPath: metaPath)), !fmData.isEmpty {
            data = fmData
        } else if ((readRes["ok"] as? NSNumber)?.intValue ?? 0) != 0 {
            if let d = readRes["data"] as? Data, !d.isEmpty {
                data = d
            } else if let s = readRes["data"] as? String {
                data = s.data(using: .utf8)
            } else {
                data = nil
            }
        } else {
            data = nil
        }

        guard let data,
              let plist = parsePlistDictionary(data: data),
              let bundleID = plist["MCMMetadataIdentifier"] as? String,
              !bundleID.isEmpty else {
            return nil
        }

        diagMetaHit += 1
        return bundleID
    }

private func resolveAppName(
    containerPath: String,
    uuid: String,
    engine: Hotd0gEngine,
    namesByBundleID: [String: String]
) -> String {
    let overrides = UserDefaults.standard.dictionary(forKey: "Hotd0gBundleNameOverrides") as? [String: String] ?? [:]

    if let directOverride = overrides[uuid] ?? overrides[containerPath], !directOverride.isEmpty {
        return directOverride
    }

    if let bundleID = metadataBundleID(containerPath: containerPath, engine: engine) {
        if let appName = namesByBundleID[bundleID], !appName.isEmpty {
            return appName
        }
        if let customName = overrides[bundleID], !customName.isEmpty {
            return customName
        }
        return bundleID
    }

    // Попытка найти подсказку в читаемых подпапках (например, для LiveContainer)
    let candidateDirs = [
        (containerPath as NSString).appendingPathComponent("Documents"),
        (containerPath as NSString).appendingPathComponent("Library")
    ]
    for dir in candidateDirs {
        let list = engine.listHotd0gPath(dir)
        let entries = (list["entries"] as? [[String: Any]]) ?? []
        if let appEntry = entries.compactMap({ $0["name"] as? String }).first(where: { $0.hasSuffix(".app") }) {
            let cleanName = (appEntry as NSString).deletingPathExtension
            if !cleanName.isEmpty {
                return cleanName
            }
        }
    }

    return "container - \(uuid)"
}

    private func loadInstalledAppNames(engine: Hotd0gEngine) -> [String: String] {
        let bundlesRoot = "/private/var/containers/Bundle/Application"
        var status = engine.inspectPath(bundlesRoot)
        if !isReadableOrListable(status) {
            _ = engine.grantAccess(path: bundlesRoot, route: .bookmark)
            status = engine.inspectPath(bundlesRoot)
        }
        guard isReadableOrListable(status) else { return [:] }

        let listRes = engine.listHotd0gPath(bundlesRoot)
        guard let bundles = listRes["entries"] as? [[String: Any]] else { return [:] }

        let fm = FileManager.default
        var map: [String: String] = [:]

        for entry in bundles {
            let bName = (entry["name"] as? String) ?? ""
            guard !bName.isEmpty, !bName.hasPrefix(".") else { continue }
            let bPath = canonicalPath((entry["path"] as? String) ?? ((bundlesRoot as NSString).appendingPathComponent(bName)))

            let subList = engine.listHotd0gPath(bPath)
            let subNames: [String]
            if let subEntries = subList["entries"] as? [[String: Any]], !subEntries.isEmpty {
                subNames = subEntries.compactMap { $0["name"] as? String }
            } else {
                subNames = (try? fm.contentsOfDirectory(atPath: bPath)) ?? []
            }

            for item in subNames where item.hasSuffix(".app") {
                let infoPath = ((bPath as NSString).appendingPathComponent(item) as NSString).appendingPathComponent("Info.plist")
                guard let data = readPlistData(at: infoPath, engine: engine),
                      let info = parsePlistDictionary(data: data),
                      let bundleID = info["CFBundleIdentifier"] as? String else { continue }
                let title = (info["CFBundleDisplayName"] as? String)
                    ?? (info["CFBundleName"] as? String)
                    ?? (item as NSString).deletingPathExtension
                if !title.isEmpty {
                    map[bundleID] = title
                }
            }
        }
        return map
    }
}
