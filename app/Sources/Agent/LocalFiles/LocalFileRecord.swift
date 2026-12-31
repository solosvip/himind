import Foundation

/// .原始数据.json 里一份电脑上的文件记的：叫什么、多大、读出来的几样。内容.md、详情都照它现算
struct LocalFileRecord: Codable, Sendable, Equatable {
    var version = 1
    /// 来源编号（video、image、file）
    var source: String
    var id: String
    /// 这一条文件夹里的文件名（原名不改）
    var file: String
    var bytes: Int64
    var reading: LocalFileReading

    /// 记下载、转文字时认它用的地址（收藏的链接也是它）
    var address: String { Self.scheme + id }
    static let scheme = "himind-local:"

    /// 标题：文件名去掉后缀
    var title: String {
        let name = (file as NSString).deletingPathExtension
        return name.isEmpty ? file : name
    }

    /// 「MOV」
    static func kindText(_ file: String) -> String { (file as NSString).pathExtension.uppercased() }

    /// 「12 MB」：按 1000 进位，和访达一样
    static func sizeText(_ bytes: Int64) -> String {
        let n = Double(bytes)
        if n >= 1e9 { return String(format: "%.1f GB", n / 1e9) }
        if n >= 1e6 { return "\(Int((n / 1e6).rounded())) MB" }
        return "\(max(1, Int((n / 1e3).rounded()))) KB"
    }
}

extension LocalFileRecord {
    init(_ raw: JSONValue) throws {
        self = try JSONDecoder().decode(LocalFileRecord.self, from: raw.encoded())
    }

    func json() throws -> JSONValue { try JSONValue.parse(JSONEncoder().encode(self)) }
}
