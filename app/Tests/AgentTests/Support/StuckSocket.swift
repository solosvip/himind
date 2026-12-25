import Foundation

/// 一句问话等满了还没回时，看后台那个口上每条连接两头各是什么样：分得出是后台没去读、读了没答，还是答了没收到
/// （待定 234：几回都是「一句没回、别的照常」，光知道没回，看不出卡在哪头）。照 Linux 的连接表看，别的系统没有这张表，回空的
enum StuckSocket {
    static func scene(port: UInt16) -> String {
        guard let file = FileHandle(forReadingAtPath: "/proc/net/tcp") else { return "" }
        defer { try? file.close() }
        // 一段段读到底：这张表不写自己多大，一口气读整个文件只拿得到头一段，连接多的时候要找的那条不在里面
        var table = Data()
        while let part = try? file.read(upToCount: 1 << 16), !part.isEmpty { table.append(part) }
        let ends = ends(in: String(decoding: table, as: UTF8.self), port: port)
        return ends.isEmpty ? "；这个口上一条连接都没有了" : "；这个口上的连接：" + ends.prefix(8).joined(separator: "；")
    }

    /// 连接表里一行是一条连接的一头：第 2、3 栏是自己和对面的地址（冒号后面是十六进制的口），第 4 栏是状态，第 5 栏是没送到、没读的字节数
    static func ends(in table: String, port: UInt16) -> [String] {
        let mine = ":" + String(format: "%04X", Int(port))
        return table.split(separator: "\n").compactMap { line -> String? in
            let parts = line.split(separator: " ")
            guard parts.count > 4 else { return nil }
            let isAgent = parts[1].hasSuffix(mine)
            guard isAgent || parts[2].hasSuffix(mine) else { return nil }
            let state: String
            switch parts[3] {
            case "01": state = "连着"
            case "04", "05": state = "自己关了"
            case "08": state = "对面关了"
            default: return nil  // 正在等人来连的、两头都关完了的，看了没用
            }
            let queues = parts[4].split(separator: ":").compactMap { Int($0, radix: 16) }
            guard queues.count == 2 else { return nil }
            let other = isAgent ? parts[2] : parts[1]
            let guest = other.split(separator: ":").last.flatMap { Int($0, radix: 16) } ?? 0
            return "\(isAgent ? "后台那头" : "问的这头")（\(guest) 号）\(state)，收到没读 \(queues[1]) 字节、没送到 \(queues[0]) 字节"
        }
    }
}
