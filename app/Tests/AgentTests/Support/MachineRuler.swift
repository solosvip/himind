import Foundation
import SQLite3

/// 量快慢的检查拿它当尺子：跑一段固定的活，看这台机器这会儿有多慢。做的事和「列表取三千条」一个样：
/// 从 SQLite 读出来、编成 JSON、在本机收发一遍。
/// 一行应用的代码都不用（SQLite 直接叫系统的那几个函数）：应用变慢了尺子不会跟着变，照样报得出来；
/// 机器慢、旁边有人挤的时候，尺子和应用一起慢，不会误报。
final class MachineRuler {
    enum Verdict: Equatable {
        case fine
        case slow(limit: Double)
        /// 机器慢过头了，量出来的说明不了代码快慢；times 是慢到平时的几倍
        case unsure(times: Double)
    }

    /// 平时的机器量一回几毫秒。2026-12-23 量了十台 ubuntu-24.04-arm，只有快慢两种：快的 6.3，慢的 8.1。
    /// 改了下面量的活、换了机器的种类，要重新量
    static let usual = 6.3
    /// 上限最多跟着放到几倍
    static let most = 2.0

    /// 量到的 took 过不过得了 limit（都是毫秒）：机器比平时慢几倍，上限就放几倍，比平时快的照原来的上限
    static func judge(_ took: Double, limit: Double, ruler: Double) -> Verdict {
        let times = ruler / usual
        let allowed = limit * min(most, max(1, times))
        if took <= allowed { return .fine }
        return times > most ? .unsure(times: times) : .slow(limit: allowed)
    }

    private struct Row: Codable {
        let id: Int64
        let name: String
        let text: String
        let address: String
        let numbers: [Int64]
    }

    private struct Broken: Error { let what: String }

    private static let rows = 1500
    private var database: OpaquePointer?

    init() throws {
        guard sqlite3_open(":memory:", &database) == SQLITE_OK else { throw Broken(what: "开库") }
        let made = sqlite3_exec(database, """
            CREATE TABLE lines (id INTEGER PRIMARY KEY, name TEXT, text TEXT, address TEXT, a INTEGER, b INTEGER, c INTEGER, d INTEGER);
            WITH RECURSIVE n(i) AS (SELECT 0 UNION ALL SELECT i + 1 FROM n WHERE i < \(Self.rows - 1))
            INSERT INTO lines SELECT i, '作者 ' || (i % 97), replace(printf('%.12c', 'x'), 'x', '一段固定的字 ' || i || ' '),
                'https://example.com/' || i || '/图.jpg', i % 97, i % 43, i % 1701, i * 101 FROM n;
            """, nil, nil, nil)
        guard made == SQLITE_OK else { throw Broken(what: "造数据") }
    }

    deinit { sqlite3_close(database) }

    /// 几毫秒：量五回，取中间的那回
    func measure() throws -> Double {
        try (0..<5).map { _ in try once() }.sorted()[2]
    }

    private func once() throws -> Double {
        let started = ContinuousClock.now
        let rows = try fetch()
        let body = try JSONEncoder().encode(rows)
        let received = try Self.pass(body)
        let took = started.duration(to: .now).components
        guard rows.count == Self.rows, received == body else { throw Broken(what: "收到的和发出的不一样") }
        return Double(took.seconds) * 1000 + Double(took.attoseconds) / 1e15
    }

    private func fetch() throws -> [Row] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, "SELECT * FROM lines ORDER BY id DESC", -1, &statement, nil) == SQLITE_OK else {
            throw Broken(what: "查")
        }
        defer { sqlite3_finalize(statement) }
        var rows: [Row] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            func text(_ column: Int32) -> String { String(cString: sqlite3_column_text(statement, column)) }
            rows.append(Row(id: sqlite3_column_int64(statement, 0), name: text(1), text: text(2), address: text(3),
                            numbers: (4..<8).map { sqlite3_column_int64(statement, $0) }))
        }
        return rows
    }

    /// 一头写、一头收，经系统走一遍
    private static func pass(_ body: Data) throws -> Data {
        #if os(Linux)
        let stream = Int32(SOCK_STREAM.rawValue)
        #else
        let stream = SOCK_STREAM
        #endif
        var ends: [Int32] = [0, 0]
        guard socketpair(AF_UNIX, stream, 0, &ends) == 0 else { throw Broken(what: "本机收发") }
        let (writing, reading) = (ends[0], ends[1])
        defer { close(reading) }
        DispatchQueue.global(qos: .userInitiated).async {
            defer { close(writing) }
            body.withUnsafeBytes { bytes in
                var sent = 0
                while sent < bytes.count {
                    let count = write(writing, bytes.baseAddress! + sent, bytes.count - sent)
                    guard count > 0 else { return }
                    sent += count
                }
            }
        }
        var received = Data()
        var piece = [UInt8](repeating: 0, count: 65536)
        while true {
            let count = read(reading, &piece, piece.count)
            guard count > 0 else { return received }
            received.append(contentsOf: piece[0..<count])
        }
    }
}
