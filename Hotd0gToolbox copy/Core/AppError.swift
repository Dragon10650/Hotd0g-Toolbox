import Foundation

enum AppError: LocalizedError, Equatable {
    case exploitUnavailable(reason: String)
    case permissionDenied(path: String)
    case fileNotFound(path: String)
    case invalidFormat(detail: String)
    case integrityCheckFailed(expected: String, actual: String)
    case unsupportedOperation(detail: String)
    case backupFailed(reason: String)

    var errorDescription: String? {
        switch self {
        case .exploitUnavailable(let reason):
            return "Механизм Hotd0g недоступен: \(reason)"
        case .permissionDenied(let path):
            return "Нет прав доступа к пути: \(path)"
        case .fileNotFound(let path):
            return "Файл или каталог не найден: \(path)"
        case .invalidFormat(let detail):
            return "Некорректный формат данных: \(detail)"
        case .integrityCheckFailed(let expected, let actual):
            return "Ошибка целостности (ожидалось \(expected), получено \(actual))"
        case .unsupportedOperation(let detail):
            return "Операция не поддерживается: \(detail)"
        case .backupFailed(let reason):
            return "Ошибка резервного копирования: \(reason)"
        }
    }
}