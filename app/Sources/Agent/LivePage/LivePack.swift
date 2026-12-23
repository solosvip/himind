import Foundation
import Shared

/// 插件交来的一整份源代码（网页这条线第 09 张）：前四个字节是目录多长（大端），接着是目录（JSON），后面是各个文件，一个挨一个。
/// 目录里写着网页的地址、当时看得见几个字，和每个文件原来的网址、类型、多大。
struct LivePack {
    struct Unreadable: Error, Equatable { let why: String }

    struct File: Codable, Equatable, Sendable {
        let url: String
        let type: String
        let size: Int
    }

    struct Head: Codable, Equatable, Sendable {
        let at: String
        let words: Int
        let files: [File]
    }

    static let mostFiles = 600

    let head: Head
    let bodies: [Data]

    init(_ data: Data) throws(Unreadable) {
        guard data.count > 4 else { throw Unreadable(why: "太短") }
        let length = data.prefix(4).reduce(0) { $0 << 8 | Int($1) }
        guard length > 0, length <= data.count - 4 else { throw Unreadable(why: "目录的长度不对") }
        let start = data.startIndex + 4
        guard let head = try? JSONDecoder().decode(Head.self, from: data[start..<(start + length)]) else { throw Unreadable(why: "目录读不懂") }
        guard head.files.count <= Self.mostFiles else { throw Unreadable(why: "文件太多") }
        guard let at = LiveAddress.place(of: head.at), head.files.contains(where: { LiveAddress.place(of: $0.url) == at }) else {
            throw Unreadable(why: "里面没有网页自己")
        }
        var bodies: [Data] = [], next = start + length
        for file in head.files {
            guard file.size >= 0, file.size <= data.endIndex - next else { throw Unreadable(why: "文件不全") }
            bodies.append(Data(data[next..<(next + file.size)]))
            next += file.size
        }
        guard next == data.endIndex else { throw Unreadable(why: "后面多出一截") }
        self.head = head
        self.bodies = bodies
    }
}
