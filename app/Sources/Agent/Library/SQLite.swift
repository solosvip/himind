import Foundation
import SQLite3

// 用系统自带的 SQLite（不另装库）。给后台的资料库用（另外只读打开旧推文数据库，第 35 张工单）：一个连接只在一个 actor 里用，所以不加锁。
// 同一个库别的连接正在写（备份、升级前拍快照、检查里另开的连接、上一个还没退干净的后台）时，先等一会儿再写，
// 不马上报「database is locked」：等到 busyWait 还没等到才算出错。
final class SQLite {
    /// 碰上别的连接正在写，最多等多久（毫秒）
    static let busyWait: Int32 = 5000

    enum Value: Equatable {
        case text(String)
        case integer(Int64)
        /// 一串字节（语义索引的向量，搜索第 05 张）
        case blob(Data)
        case null

        /// 存成字节的字（别的程序写的库里可能有）照 UTF-8 读，和以前一样拿得到
        var text: String? {
            switch self {
            case .text(let value): value
            case .blob(let data): String(decoding: data, as: UTF8.self)
            default: nil
            }
        }
        var integer: Int64? { if case .integer(let value) = self { value } else { nil } }
        var blob: Data? { if case .blob(let value) = self { value } else { nil } }
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
        /// SQLite 说的错误码（不是 SQLite 说的错是 0）
        var code: Int32 = 0

        /// 库文件坏了、不是数据库（备份时它正写着、还原回来是半截的）
        var corrupt: Bool { code == SQLITE_CORRUPT || code == SQLITE_NOTADB }
    }

    private let handle: OpaquePointer
    /// 准备好了、眼下没在用的句子。同一句话从头看一遍要的时间是真跑它的好几倍，一回动几千行时大半花在这上面
    private var ready: [String: OpaquePointer] = [:]
    /// 从头准备过几句（检查看它）
    private(set) var prepared = 0
    /// 最多留几句，满了全放掉重来；比这长的（一长串编号拼进去的）不留，下回多半不是同一句
    static let mostReady = 200, longestReady = 2000

    /// readOnly：只读打开别人的库（导入旧推文数据库，第 35 张工单）：照 SQLite 的 mode=ro 打开，写不进去、也不建文件；
    /// 那个库开着 WAL 时 SQLite 照它的规矩用旁边的 -wal、-shm，库文件本身一个字节都不动
    init(path: String, readOnly: Bool = false) throws {
        var handle: OpaquePointer?
        let flags = readOnly ? SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_NOMUTEX : SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX
        let name = readOnly ? Self.readOnlyURI(path) : path
        guard sqlite3_open_v2(name, &handle, flags, nil) == SQLITE_OK, let handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "打不开"
            sqlite3_close(handle)
            throw Failure(description: "无法打开数据库 \(path)：\(message)")
        }
        sqlite3_busy_timeout(handle, Self.busyWait)
        self.handle = handle
    }

    deinit {
        for statement in ready.values { sqlite3_finalize(statement) }
        sqlite3_close(handle)
    }

    /// file: 网址里路径的 ? # % 要转义，不然被当成参数
    private static func readOnlyURI(_ path: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "?#%")
        return "file:" + (path.addingPercentEncoding(withAllowedCharacters: allowed) ?? path) + "?mode=ro"
    }

    func execute(_ sql: String, _ values: [Value] = []) throws {
        _ = try rows(sql, values)
    }

    func rows(_ sql: String, _ values: [Value] = []) throws -> [[Value]] {
        var result: [[Value]] = []
        try each(sql, values) { result.append($0) }
        return result
    }

    /// 一行一行地交给 row，不攒成一整串（语义索引整块读进内存时，几百 MB 的向量不在这里先放一份）
    func each(_ sql: String, _ values: [Value] = [], _ row: ([Value]) throws -> Void) throws {
        let statement = try take(sql)
        defer { giveBack(statement, sql) }
        for (index, value) in values.enumerated() {
            let position = Int32(index + 1)
            switch value {
            case .text(let text): sqlite3_bind_text(statement, position, text, -1, SQLITE_TRANSIENT)
            case .integer(let number): sqlite3_bind_int64(statement, position, number)
            case .blob(let data): _ = data.withUnsafeBytes { sqlite3_bind_blob(statement, position, $0.baseAddress, Int32($0.count), SQLITE_TRANSIENT) }
            case .null: sqlite3_bind_null(statement, position)
            }
        }
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: try row((0..<sqlite3_column_count(statement)).map { column(statement, $0) })
            case SQLITE_DONE: return
            default: throw failure(sql)
            }
        }
    }

    /// 拿走一句准备好的。拿走了就不在 ready 里：这一句还没走完、里头又问同一句的，另准备一份。
    /// 表改过了也不用管，SQLite 自己会重新准备
    private func take(_ sql: String) throws -> OpaquePointer? {
        if let kept = ready.removeValue(forKey: sql) { return kept }
        var statement: OpaquePointer?
        let code = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard code == SQLITE_OK else {
            let failure = failure(sql)
            // 表名、列名写错的（SQLITE_ERROR）是代码错了：后台干活的那几队接住了只记一行日志，检查里照样全绿，所以检查时当场停下
            assert(code != SQLITE_ERROR, "这句查询写错了：\(failure)")
            throw failure
        }
        prepared += 1
        return statement
    }

    /// 用完还回来：退到开头、填的都清掉，不占着库。只留查和写的：改设置的（PRAGMA）有的在准备那一下就跑了，留着下回等于没跑
    private func giveBack(_ statement: OpaquePointer?, _ sql: String) {
        guard let statement, ready[sql] == nil, sql.utf8.count <= Self.longestReady,
              ["SELECT", "INSERT", "UPDATE", "DELETE", "WITH"].contains(where: sql.hasPrefix) else {
            sqlite3_finalize(statement)
            return
        }
        sqlite3_reset(statement)
        sqlite3_clear_bindings(statement)
        if ready.count >= Self.mostReady {
            for old in ready.values { sqlite3_finalize(old) }
            ready = [:]
        }
        ready[sql] = statement
    }

    /// 跑几句用分号隔开的 SQL（建表这类，不带参数）
    func script(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw failure(sql) }
    }

    /// 一组写要么全成、要么全不成。已经在一笔里的：里面这一组没成，只退这一组，成了也要等外面那一笔成了才算数
    func transaction<T>(_ body: () throws -> T) throws -> T {
        let outer = sqlite3_get_autocommit(handle) != 0
        try execute(outer ? "BEGIN IMMEDIATE" : "SAVEPOINT inner_step")
        do {
            let result = try body()
            try execute(outer ? "COMMIT" : "RELEASE inner_step")
            return result
        } catch {
            try? execute(outer ? "ROLLBACK" : "ROLLBACK TO inner_step")
            if !outer { try? execute("RELEASE inner_step") }
            throw error
        }
    }

    private func column(_ statement: OpaquePointer?, _ index: Int32) -> Value {
        switch sqlite3_column_type(statement, index) {
        case SQLITE_INTEGER: .integer(sqlite3_column_int64(statement, index))
        case SQLITE_NULL: .null
        case SQLITE_BLOB: .blob(bytes(statement, index))
        default: .text(String(cString: sqlite3_column_text(statement, index)))
        }
    }

    /// SQLite 的说法：先要字节的地址、再要有几个字节；空的地址是 nil
    private func bytes(_ statement: OpaquePointer?, _ index: Int32) -> Data {
        guard let start = sqlite3_column_blob(statement, index) else { return Data() }
        return Data(bytes: start, count: Int(sqlite3_column_bytes(statement, index)))
    }

    private func failure(_ sql: String) -> Failure {
        Failure(description: "数据库出错：\(String(cString: sqlite3_errmsg(handle)))（\(sql)）", code: sqlite3_errcode(handle))
    }
}

// SQLite 的 C 接口要的常量：告诉它马上把字符串拷一份
private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
