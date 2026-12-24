import Foundation
import Testing
@testable import Agent

// 两个连接对着同一个库（检查/07：检查里另开连接加触发器、上一个后台还没退干净时，偶发「database is locked」）
@Suite struct SQLiteTests {
    /// 一个连接交给另一个线程用（SQLite 连接同一时刻只在一个线程上用就行）
    final class Handed: @unchecked Sendable {
        let database: SQLite
        init(_ database: SQLite) { self.database = database }
    }

    @Test("别的连接正在写：先等它写完再写，不马上报锁着") func waitsForOtherWriter() throws {
        let file = TestTemp.root.appending(path: "himind-sqlite-test-\(UUID().uuidString).sqlite")
        defer { for tail in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: file.path + tail) } }
        let first = try SQLite(path: file.path)
        try first.execute("PRAGMA journal_mode = WAL")
        try first.execute("CREATE TABLE t (n INTEGER)")
        let second = try SQLite(path: file.path)

        // 第一个连接占着写锁，0.3 秒后才写完
        try first.execute("BEGIN IMMEDIATE")
        try first.execute("INSERT INTO t VALUES (1)")
        let handed = Handed(first)
        // 自己开一个线程写完：全部测试一起跑时公用的线程池常被占满，排到它可能要好几秒
        Thread {
            Thread.sleep(forTimeInterval: 0.3)
            try? handed.database.execute("COMMIT")
        }.start()

        let start = Date()
        try second.execute("INSERT INTO t VALUES (2)")
        // 防：没设等锁，第二个连接立刻报「database is locked」（上面那行就抛出来了）
        #expect(Date().timeIntervalSince(start) >= 0.2)
        #expect(try second.rows("SELECT n FROM t ORDER BY n").map { $0[0].integer } == [1, 2])
    }

    @Test("同一句反复跑只准备一回：上回填的不留到下回，没走完时里头又问同一句也对，表添了一栏照新的读") func reuses() throws {
        let database = try SQLite(path: ":memory:")
        try database.execute("CREATE TABLE t (n INTEGER, name TEXT)")
        for n in 0..<5 { try database.execute("INSERT INTO t VALUES (?, ?)", [.integer(Int64(n)), .text("第 \(n) 行")]) }
        #expect(database.prepared == 2, "建表一句，五回添一行只准备一回")

        let ask = "SELECT n FROM t WHERE n >= ? ORDER BY n"
        #expect(try database.rows(ask, [.integer(3)]) == [[.integer(3)], [.integer(4)]])
        #expect(try database.rows(ask) == [], "这回没填，不能还照上回的 3 找")
        var pairs: [[SQLite.Value]] = []
        try database.each(ask, [.integer(3)]) { row in pairs.append(row + (try database.rows(ask, [.integer(4)]).flatMap { $0 })) }
        #expect(pairs == [[.integer(3), .integer(4)], [.integer(4), .integer(4)]])

        let whole = "SELECT * FROM t WHERE n = 0"
        #expect(try database.rows(whole) == [[.integer(0), .text("第 0 行")]])
        try database.execute("ALTER TABLE t ADD COLUMN more TEXT")
        #expect(try database.rows(whole) == [[.integer(0), .text("第 0 行"), .null]])
        for n in 0..<(SQLite.mostReady * 2) { #expect(try database.rows("SELECT \(n)") == [[.integer(Int64(n))]]) }
    }

    @Test("改设置的那几句每回都真跑：开、关、再开，是开着的") func settings() throws {
        let database = try SQLite(path: ":memory:")
        for on in ["ON", "OFF", "ON"] { try database.execute("PRAGMA foreign_keys = \(on)") }
        #expect(try database.rows("PRAGMA foreign_keys") == [[.integer(1)]])
    }

    @Test("看到一半不看了、写了一半出错：都不占着库，别的连接马上写得进去，这张表也删得掉") func letsGo() throws {
        struct Enough: Error {}
        let file = TestTemp.root.appending(path: "himind-sqlite-test-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: file) }
        let first = try SQLite(path: file.path), second = try SQLite(path: file.path)
        try first.execute("CREATE TABLE t (n INTEGER UNIQUE)")
        for n in 1...3 { try first.execute("INSERT INTO t VALUES (?)", [.integer(Int64(n))]) }
        #expect(throws: Enough.self) { try first.each("SELECT n FROM t") { _ in throw Enough() } }
        #expect(throws: SQLite.Failure.self) { try first.execute("INSERT INTO t VALUES (?)", [.integer(3)]) }
        let start = Date()
        try second.execute("INSERT INTO t VALUES (4)")
        #expect(Date().timeIntervalSince(start) < 3, "等了锁")
        try first.execute("INSERT INTO t VALUES (?)", [.integer(5)])
        #expect(try first.rows("SELECT COUNT(*) FROM t") == [[.integer(5)]])
        try first.execute("DROP TABLE t")
    }
}
