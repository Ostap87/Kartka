// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
// Minimal wrapper over the system SQLite (libsqlite3). No third-party code.

import Foundation
import SQLite3

/// Apple's SQLite open flag from <sqlite3.h>: create the database and its
/// journal/WAL files with NSFileProtectionComplete. Defined here because the
/// macro may not be imported into Swift.
let spikeSQLiteOpenFileProtectionComplete: Int32 = 0x0010_0000
/// SQLITE_FCNTL_PERSIST_WAL from <sqlite3.h>: keep -wal and -shm after the last
/// connection closes, so their protection class can be inspected.
let spikeSQLiteFcntlPersistWAL: Int32 = 10
private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

final class SpikeDatabase {
    private var db: OpaquePointer?

    /// Read-write opens always use Complete file protection and persistent WAL;
    /// `create` adds SQLITE_OPEN_CREATE. Read-only opens never write.
    /// Every connection uses temp_store=MEMORY (no SQLite temp files on disk).
    init(path: String, create: Bool, readOnly: Bool = false) throws {
        var flags: Int32
        if readOnly {
            flags = SQLITE_OPEN_READONLY
        } else {
            flags = SQLITE_OPEN_READWRITE | spikeSQLiteOpenFileProtectionComplete
            if create { flags |= SQLITE_OPEN_CREATE }
        }
        let rc = sqlite3_open_v2(path, &db, flags, nil)
        guard rc == SQLITE_OK else {
            let message = String(cString: sqlite3_errmsg(db))
            sqlite3_close(db)
            db = nil
            throw SpikeError.sqlite("open", rc, message)
        }
        sqlite3_exec(db, "PRAGMA temp_store=MEMORY;", nil, nil, nil)
        if !readOnly {
            var one: Int32 = 1
            sqlite3_file_control(db, "main", spikeSQLiteFcntlPersistWAL, &one)
        }
    }

    deinit { sqlite3_close(db) }

    func exec(_ sql: String) throws {
        let rc = sqlite3_exec(db, sql, nil, nil, nil)
        guard rc == SQLITE_OK else { throw SpikeError.sqlite("exec", rc, lastMessage) }
    }

    func putMeta(_ key: String, _ value: Data) throws {
        let stmt = try prepare("INSERT OR REPLACE INTO meta(k, v) VALUES(?, ?);")
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, key, -1, sqliteTransient)
        bindBlob(stmt, 2, value)
        try stepDone(stmt, "putMeta")
    }

    func meta(_ key: String) throws -> Data? {
        let stmt = try prepare("SELECT v FROM meta WHERE k = ?;")
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, key, -1, sqliteTransient)
        return try stepBlob(stmt, "meta")
    }

    func putRecord(id: Int64, ciphertext: Data) throws {
        let stmt = try prepare("INSERT OR REPLACE INTO records(id, ct) VALUES(?, ?);")
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int64(stmt, 1, id)
        bindBlob(stmt, 2, ciphertext)
        try stepDone(stmt, "putRecord")
    }

    func record(id: Int64) throws -> Data? {
        let stmt = try prepare("SELECT ct FROM records WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int64(stmt, 1, id)
        return try stepBlob(stmt, "record")
    }

    func recordCount() throws -> Int {
        let stmt = try prepare("SELECT COUNT(*) FROM records;")
        defer { sqlite3_finalize(stmt) }
        let rc = sqlite3_step(stmt)
        guard rc == SQLITE_ROW else { throw SpikeError.sqlite("count", rc, lastMessage) }
        return Int(sqlite3_column_int64(stmt, 0))
    }

    // MARK: Helpers

    private var lastMessage: String { String(cString: sqlite3_errmsg(db)) }

    private func prepare(_ sql: String) throws -> OpaquePointer? {
        var stmt: OpaquePointer?
        let rc = sqlite3_prepare_v2(db, sql, -1, &stmt, nil)
        guard rc == SQLITE_OK else { throw SpikeError.sqlite("prepare", rc, lastMessage) }
        return stmt
    }

    private func bindBlob(_ stmt: OpaquePointer?, _ index: Int32, _ data: Data) {
        _ = data.withUnsafeBytes { buffer in
            sqlite3_bind_blob(stmt, index, buffer.baseAddress, Int32(buffer.count), sqliteTransient)
        }
    }

    private func stepDone(_ stmt: OpaquePointer?, _ operation: String) throws {
        let rc = sqlite3_step(stmt)
        guard rc == SQLITE_DONE else { throw SpikeError.sqlite(operation, rc, lastMessage) }
    }

    private func stepBlob(_ stmt: OpaquePointer?, _ operation: String) throws -> Data? {
        let rc = sqlite3_step(stmt)
        if rc == SQLITE_DONE { return nil }
        guard rc == SQLITE_ROW else { throw SpikeError.sqlite(operation, rc, lastMessage) }
        guard let pointer = sqlite3_column_blob(stmt, 0) else { return Data() }
        return Data(bytes: pointer, count: Int(sqlite3_column_bytes(stmt, 0)))
    }
}
