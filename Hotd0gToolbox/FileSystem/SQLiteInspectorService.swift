import Foundation
import SQLite3

final class SQLiteInspectorService {
    static let shared = SQLiteInspectorService()
    private init() {}

    func listTables(databasePath: String) throws -> [String] {
        guard Hotd0gExploitShim.canAccessDirectoryPath(databasePath, writable: false) else {
            throw AppError.permissionDenied(path: databasePath)
        }
        var db: OpaquePointer?
        guard sqlite3_open_v2(databasePath, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            let msg = db.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "sqlite3_open_v2 failed"
            sqlite3_close(db)
            throw AppError.invalidFormat(detail: msg)
        }
        defer { sqlite3_close(db) }

        let sql = "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw AppError.invalidFormat(detail: String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }

        var tables: [String] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let cText = sqlite3_column_text(stmt, 0) {
                tables.append(String(cString: cText))
            }
        }
        return tables
    }
}