/// 一篇里的图按出现先后编号（1.webp、2.webp……）：同一个地址只编一个号，内容.md 里写的和要下载的照同一份。
/// vectors：地址是 SVG 的叫 3.svg、原样存（VectorPicture，GitHub 的说明书）；不写的一律叫 .webp
final class NumberedImages {
    private(set) var order: [String] = []
    var first: String? { order.first }

    private let vectors: Bool

    init(vectors: Bool = false) { self.vectors = vectors }

    func contains(_ url: String) -> Bool { order.contains(url) }

    func name(_ url: String) -> String {
        if !order.contains(url) { order.append(url) }
        return "\(order.firstIndex(of: url)! + 1)" + (vectors && VectorPicture.named(url) ? VectorPicture.ending : ".webp")
    }
}
