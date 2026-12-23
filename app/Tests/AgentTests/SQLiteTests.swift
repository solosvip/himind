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
}
