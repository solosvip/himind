import Foundation

// 详情里「从备份恢复」（备份整理第 10 张）：这一条只在备份里的图片、视频（在 himind 里删了的、本机丢了坏了的）。
// 详情里那几处的替换图上、右键菜单里有「从备份恢复」；点了照「整理备份」的记法（TidyAPI.decide）把这一条的都定成恢复，后台在后面取回来，
// 取回来以后推送「这条变了」，详情再要一次就是存好的图。
extension ItemDetail {
    public struct Backup: Codable, Sendable, Equatable {
        /// 恢复时交给 TidyAPI.decide 的：收藏文件夹、有哪几类（only 在 himind 里删的、broken 本机丢了坏了的）
        public var folder: String
        public var kinds: [TidyAPI.Kind]
        /// 图片/ 里的文件名（视频封面也在这里）、视频/ 里的文件名
        public var images: [String]
        public var videos: [String]
        /// 普通网页的原版里只在备份里的那几样，原版/ 里的文件名（网页这条线第 06 张）；没有不写
        public var pages: [String]?
        /// 电脑上拖进来的原件只在备份里（丢了、坏了）；不是不写
        public var original: Bool?
        /// 那份原件还在、但坏了（详情里写「已损坏」不写「已丢失」）；不是不写
        public var damaged: Bool?
        /// 在哪几个备份位置（编号，和 BackupAPI 的一样）；删了还没备份过一回的是空的：哪个位置都可能有
        public var places: [String]
        /// 都定了恢复（在整理备份里、详情里点的），还没取回来
        public var restoring: Bool
        /// 定了恢复、没做成的原因
        public var problem: String?

        public init(folder: String, kinds: [TidyAPI.Kind], images: [String], videos: [String], places: [String], restoring: Bool, problem: String? = nil,
                    pages: [String]? = nil, original: Bool? = nil, damaged: Bool? = nil) {
            self.folder = folder
            self.kinds = kinds
            self.images = images
            self.videos = videos
            self.pages = pages
            self.places = places
            self.restoring = restoring
            self.problem = problem
            self.original = original
            self.damaged = damaged
        }
    }
}
