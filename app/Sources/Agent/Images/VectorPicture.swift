import Foundation

/// 矢量图（SVG，GitHub这条线第 18 张）：说明书里的示意图、流程图多是它。原样存、不转成 WebP：放多大都清楚，会动的也还会动；
/// 窗口只当图片显示，里面夹的程序不跑、不上网。名字照地址起（NumberedImages），地址上看不出来的照别的图办，转不了就从原网站看。
enum VectorPicture {
    static let ending = ".svg"

    /// 照地址看是不是
    static func named(_ address: String) -> Bool { URL(string: address)?.path.lowercased().hasSuffix(ending) == true }

    /// 下来的真是一张 SVG，不是出错时回的网页
    static func isOne(_ data: Data) -> Bool {
        let head = String(decoding: data.prefix(4096), as: UTF8.self).lowercased()
        return head.contains(/^[\s\u{FEFF}]*</) && head.contains(/<svg[\s>]/) && !head.contains("<html")
    }
}
