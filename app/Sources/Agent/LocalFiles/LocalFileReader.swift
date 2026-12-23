import Foundation

/// 一份拖进来的文件里读得出什么（电脑上的文件，第 01 张）。底子把文件拷好、核对过以后交给它，读出来的写进原始数据；各类文件各写一个读法
protocol LocalFileReader: Sendable {
    /// 管哪些后缀（小写，不带点）
    var extensions: Set<String> { get }
    /// file 是资料库里的那一份，只读、不许改它。读不出字不算错：照收，在 trouble 里说为什么；真打不开的才抛
    func read(_ file: URL) async throws -> LocalFileReading
}

/// 读出来的几样；没有的留空
struct LocalFileReading: Codable, Sendable, Equatable {
    /// 一段正文（Markdown）。PDF 一页一段，page 从 1 起；别的 page 是 nil
    struct Section: Codable, Sendable, Equatable {
        var page: Int? = nil
        var text: String
    }

    var sections: [Section] = []
    /// 搜不到里面的字、放不了的原因，写给用户看的一句话
    var trouble: String? = nil
    var pages: Int? = nil
    /// 图片、视频转正以后的宽高
    var width: Int? = nil
    var height: Int? = nil
    /// 视频多长，秒
    var seconds: Double? = nil
    /// 视频：苹果系统自己放不放得了
    var plays: Bool? = nil
}
