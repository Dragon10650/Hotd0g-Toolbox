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
    if trimmed.hasPrefix("/var/mobile/") { return "/private" + trimmed }
    if trimmed == "/var/containers" { return "/private/var/containers" }
    if trimmed.hasPrefix("/var/containers/") { return "/private" + trimmed }
    return trimmed
}

final class AppDataService {
    static let shared = AppDataService()
    private init() {}

    private let cacheQueue = DispatchQueue(label: "com.hotd0gtoolbox.appdata.cache")
    private let cacheTTL: TimeInterval = 15.0
    private var cachedContainers: [AppContainerSummary]?
    private var cachedAt: Date?
    private var isScanning = false

    private var metadataDeniedForSession = false
    private var loggedSampleMetadata = false

    private struct NameStats {
        var total = 0
        var byMap = 0
        var byOverride = 0
        var bySavedState = 0
        var byITunes = 0
        var byInfo = 0
        var bySubdir = 0
        var fallbackUUID = 0
    }

    func invalidateCache() {
        cacheQueue.sync {
            cachedContainers = nil
            cachedAt = nil
        }
    }

    func discoverContainers(forceRefresh: Bool = false) -> [AppContainerSummary] {
        var shouldRunScan = false
        var snapshot: [AppContainerSummary]?

        cacheQueue.sync {
            let now = Date()
            if !forceRefresh,
               let cached = cachedContainers,
               let ts = cachedAt,
               now.timeIntervalSince(ts) < cacheTTL {
                snapshot = cached
                return
            }

            if isScanning, let cached = cachedContainers {
                snapshot = cached
                return
            }

            isScanning = true
            shouldRunScan = true
        }

        if let snapshot, !shouldRunScan {
            return snapshot
        }

        let scanned = performDiscovery()

        cacheQueue.sync {
            cachedContainers = scanned
            cachedAt = Date()
            isScanning = false
        }

        return scanned
    }

    private func performDiscovery() -> [AppContainerSummary] {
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
        var stats = NameStats()

        for dict in rawEntries {
            let uuid = (dict["name"] as? String) ?? ""
            guard !uuid.isEmpty, !uuid.hasPrefix(".") else { continue }

            let rawPath = (dict["path"] as? String) ?? ((containersRoot as NSString).appendingPathComponent(uuid))
            let cPath = canonicalPath(rawPath)

            guard cPath.hasPrefix(containersRoot + "/"), cPath != containersRoot else { continue }
            guard seenPaths.insert(cPath).inserted else { continue }

            stats.total += 1
            let resolvedName = resolveAppName(
                containerPath: cPath,
                uuid: uuid,
                engine: engine,
                namesByBundleID: displayNamesByBundleID,
                stats: &stats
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

        Hotd0gLogStore.shared.append(
            "APPDATA names total=\(stats.total) map=\(stats.byMap) override=\(stats.byOverride) savedState=\(stats.bySavedState) itunes=\(stats.byITunes) info=\(stats.byInfo) subdir=\(stats.bySubdir) fallback=\(stats.fallbackUUID) metaDenied=\(metadataDeniedForSession ? 1 : 0)"
        )

        return result.sorted { lhs, rhs in
            if lhs.rootPath == ownRoot { return true }
            if rhs.rootPath == ownRoot { return false }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private func readPlistData(at path: String, engine: Hotd0gEngine, isMetadata: Bool = false) -> Data? {
        if isMetadata && metadataDeniedForSession {
            return nil
        }

        if let fmData = try? Data(contentsOf: URL(fileURLWithPath: path)), !fmData.isEmpty {
            return fmData
        }

        let readRes = engine.readHotd0gFile(path, offset: 0, maxBytes: 65536)
        if isMetadata && !loggedSampleMetadata {
            loggedSampleMetadata = true
            Hotd0gLogStore.shared.append("META sample path=\(path) res=\(readRes)")
        }

        let ok = ((readRes["ok"] as? NSNumber)?.intValue ?? 0) != 0
        if !ok {
            let errnoVal = (readRes["errnoValue"] as? NSNumber)?.intValue ?? 0
            if isMetadata && errnoVal == 1 {
                metadataDeniedForSession = true
            }
            return nil
        }

        if let data = readRes["data"] as? Data, !data.isEmpty {
            return data
        }
        if let str = readRes["data"] as? String {
            return str.data(using: .utf8)
        }
        return nil
    }

    private func parsePlistDictionary(data: Data) -> [String: Any]? {
        try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }

    private func metadataBundleID(containerPath: String, engine: Hotd0gEngine) -> String? {
        let metaPath = (containerPath as NSString)
            .appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
        guard let data = readPlistData(at: metaPath, engine: engine, isMetadata: true),
              let plist = parsePlistDictionary(data: data),
              let bundleID = plist["MCMMetadataIdentifier"] as? String,
              !bundleID.isEmpty else {
            return nil
        }
        return bundleID
    }

    private func findSavedApplicationStateBundleID(containerPath: String, engine: Hotd0gEngine) -> String? {
        let stateDir = ((containerPath as NSString).appendingPathComponent("Library") as NSString)
            .appendingPathComponent("Saved Application State")

        let list = engine.listHotd0gPath(stateDir)
        let entries = (list["entries"] as? [[String: Any]]) ?? []

        for entry in entries {
            guard var name = entry["name"] as? String, !name.isEmpty, !name.hasPrefix(".") else { continue }
            if name.hasSuffix(".savedState") {
                name = String(name.dropLast(".savedState".count))
            }
            if name.hasSuffix(".app") {
                name = String(name.dropLast(".app".count))
            }
            if name.contains(".") {
                return name
            }
        }
        return nil
    }

    private func findITunesMetadataName(containerPath: String, engine: Hotd0gEngine) -> String? {
        let candidates = [
            (containerPath as NSString).appendingPathComponent("iTunesMetadata.plist"),
            ((containerPath as NSString).appendingPathComponent("Documents") as NSString).appendingPathComponent("iTunesMetadata.plist"),
            ((containerPath as NSString).appendingPathComponent("Library") as NSString).appendingPathComponent("iTunesMetadata.plist")
        ]

        for path in candidates {
            guard let data = readPlistData(at: path, engine: engine),
                  let plist = parsePlistDictionary(data: data) else { continue }

            let title = (plist["itemName"] as? String)
                ?? (plist["playlistName"] as? String)
                ?? (plist["softwareVersionBundleId"] as? String)
            if let title, !title.isEmpty {
                return title
            }
        }
        return nil
    }

    private func findInternalInfoPlistName(
        containerPath: String,
        engine: Hotd0gEngine,
        namesByBundleID: [String: String]
    ) -> String? {
        let candidateDirs = [
            (containerPath as NSString).appendingPathComponent("Documents"),
            (containerPath as NSString).appendingPathComponent("Library")
        ]

        for dir in candidateDirs {
            let directInfo = (dir as NSString).appendingPathComponent("Info.plist")
            if let name = extractAppNameFromInfoPlist(at: directInfo, engine: engine, namesByBundleID: namesByBundleID) {
                return name
            }

            let list = engine.listHotd0gPath(dir)
            let entries = (list["entries"] as? [[String: Any]]) ?? []
            for entry in entries {
                guard let name = entry["name"] as? String, name.hasSuffix(".app") else { continue }
                let appDir = (dir as NSString).appendingPathComponent(name)
                let infoPath = (appDir as NSString).appendingPathComponent("Info.plist")
                if let resolved = extractAppNameFromInfoPlist(at: infoPath, engine: engine, namesByBundleID: namesByBundleID) {
                    return resolved
                }
            }
        }
        return nil
    }

    private func extractAppNameFromInfoPlist(
        at path: String,
        engine: Hotd0gEngine,
        namesByBundleID: [String: String]
    ) -> String? {
        guard let data = readPlistData(at: path, engine: engine),
              let info = parsePlistDictionary(data: data) else { return nil }

        if let bundleID = info["CFBundleIdentifier"] as? String,
           let mapped = namesByBundleID[bundleID], !mapped.isEmpty {
            return mapped
        }
        let title = (info["CFBundleDisplayName"] as? String)
            ?? (info["CFBundleName"] as? String)
        if let title, !title.isEmpty {
            return title
        }
        return nil
    }

    private func resolveAppName(
        containerPath: String,
        uuid: String,
        engine: Hotd0gEngine,
        namesByBundleID: [String: String],
        stats: inout NameStats
    ) -> String {
        let overrides = UserDefaults.standard.dictionary(forKey: "Hotd0gBundleNameOverrides") as? [String: String] ?? [:]

        if let direct = overrides[uuid] ?? overrides[containerPath], !direct.isEmpty {
            stats.byOverride += 1
            return direct
        }

        if let bundleID = metadataBundleID(containerPath: containerPath, engine: engine) {
            if let appName = namesByBundleID[bundleID], !appName.isEmpty {
                stats.byMap += 1
                return appName
            }
            if let custom = overrides[bundleID], !custom.isEmpty {
                stats.byOverride += 1
                return custom
            }
        }

        if let savedStateBundleID = findSavedApplicationStateBundleID(containerPath: containerPath, engine: engine) {
            if let appName = namesByBundleID[savedStateBundleID], !appName.isEmpty {
                stats.byMap += 1
                return appName
            }
            if let custom = overrides[savedStateBundleID], !custom.isEmpty {
                stats.byOverride += 1
                return custom
            }
            stats.bySavedState += 1
            return savedStateBundleID
        }

        if let itunesName = findITunesMetadataName(containerPath: containerPath, engine: engine) {
            stats.byITunes += 1
            return itunesName
        }

        if let infoName = findInternalInfoPlistName(
            containerPath: containerPath,
            engine: engine,
            namesByBundleID: namesByBundleID
        ) {
            stats.byInfo += 1
            return infoName
        }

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
                    stats.bySubdir += 1
                    return cleanName
                }
            }
        }

        stats.fallbackUUID += 1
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
