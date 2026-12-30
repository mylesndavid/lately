import Foundation
import SQLite3

public struct DatabaseError: Error, CustomStringConvertible {
    public let description: String
}

enum SQLValue {
    case null, int(Int64), real(Double), text(String), blob(Data)

    static func text(orNull value: String?) -> SQLValue { value.map(SQLValue.text) ?? .null }
    static func blob(orNull value: Data?) -> SQLValue { value.map(SQLValue.blob) ?? .null }
}

/// A thin wrapper over the system SQLite. Not `Sendable`: each connection belongs to one actor.
final class Database {
    private let handle: OpaquePointer

    init(url: URL, readOnly: Bool = false) throws {
        var connection: OpaquePointer?
        let flags = readOnly ? SQLITE_OPEN_READONLY : SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE
        let status = sqlite3_open_v2(url.path, &connection, flags, nil)
        guard status == SQLITE_OK, let connection else {
            sqlite3_close_v2(connection)
            throw DatabaseError(description: String(cString: sqlite3_errstr(status)))
        }
        handle = connection
        sqlite3_busy_timeout(handle, 500)
    }

    deinit { sqlite3_close_v2(handle) }

    var lastInsertedID: Int64 { sqlite3_last_insert_rowid(handle) }

    func run(_ sql: String, _ arguments: [SQLValue] = []) throws {
        _ = try query(sql, arguments) { _ in }
    }

    func query<T>(_ sql: String, _ arguments: [SQLValue] = [], map: (Row) -> T) throws -> [T] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw lastError
        }
        defer { sqlite3_finalize(statement) }

        for (index, argument) in arguments.enumerated() {
            guard bind(argument, to: statement, at: Int32(index + 1)) == SQLITE_OK else { throw lastError }
        }

        var rows: [T] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: rows.append(map(Row(statement: statement)))
            case SQLITE_DONE: return rows
            default: throw lastError
            }
        }
    }

    func transaction<T>(_ body: () throws -> T) throws -> T {
        try run("BEGIN IMMEDIATE")
        do {
            let result = try body()
            try run("COMMIT")
            return result
        } catch {
            try? run("ROLLBACK")
            throw error
        }
    }

    private var lastError: DatabaseError {
        DatabaseError(description: String(cString: sqlite3_errmsg(handle)))
    }

    private func bind(_ value: SQLValue, to statement: OpaquePointer, at index: Int32) -> Int32 {
        // SQLITE_TRANSIENT: SQLite copies the bytes before the call returns.
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        switch value {
        case .null: return sqlite3_bind_null(statement, index)
        case .int(let int): return sqlite3_bind_int64(statement, index, int)
        case .real(let double): return sqlite3_bind_double(statement, index, double)
        case .text(let string):
            return sqlite3_bind_text64(
                statement, index, string, UInt64(string.utf8.count), transient, UInt8(SQLITE_UTF8))
        case .blob(let data):
            return data.withUnsafeBytes {
                sqlite3_bind_blob64(statement, index, $0.baseAddress, UInt64($0.count), transient)
            }
        }
    }
}

struct Row {
    fileprivate let statement: OpaquePointer

    func int(_ column: Int32) -> Int64 { sqlite3_column_int64(statement, column) }
    func double(_ column: Int32) -> Double { sqlite3_column_double(statement, column) }

    func string(_ column: Int32) -> String? {
        sqlite3_column_text(statement, column).map { String(cString: $0) }
    }

    func data(_ column: Int32) -> Data? {
        sqlite3_column_blob(statement, column).map {
            Data(bytes: $0, count: Int(sqlite3_column_bytes(statement, column)))
        }
    }
}

/// Turns what someone typed into a SQL condition: every word has to appear, in any order.
struct SearchTerms {
    let condition: String
    let arguments: [SQLValue]

    init(_ query: String, column: String) {
        let words = query.split(whereSeparator: \.isWhitespace)
        condition = words.isEmpty
            ? "1"
            : words.map { _ in "\(column) LIKE ? ESCAPE '\\'" }.joined(separator: " AND ")
        arguments = words.map { word in
            let escaped = word
                .replacing("\\", with: "\\\\")
                .replacing("%", with: "\\%")
                .replacing("_", with: "\\_")
            return .text("%\(escaped)%")
        }
    }
}
