/// 一篇里的图按出现先后编号（1.webp、2.webp……）：同一个地址只编一个号，内容.md 里写的和要下载的照同一份
final class NumberedImages {
    private(set) var order: [String] = []
    var first: String? { order.first }

    static func name(_ index: Int) -> String { "\(index + 1).webp" }
    func contains(_ url: String) -> Bool { order.contains(url) }

    func name(_ url: String) -> String {
        if let index = order.firstIndex(of: url) { return Self.name(index) }
        order.append(url)
        return Self.name(order.count - 1)
    }
}
