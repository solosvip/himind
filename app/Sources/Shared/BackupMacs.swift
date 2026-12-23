import Foundation

// 两台 Mac 往同一个备份位置写同一个资料库（备份整理第 02 张，照用户点过头的小样）：换了新 Mac、旧的还在备份时，
// 后台发现了先停下清理（备份照做），备份页问一句那台还在不在用；还原时那里有几个资料库的备份，「查找备份」回各是哪台 Mac 的，挑哪个还原哪个。
extension BackupAPI {
    /// POST {"choice": "retired" | "separate", "merge": true}：照用户答的办，回 Backup（merge 只跟着 retired，第 11 张）
    public static let macs = "/v1/backup/macs"

    /// 另一台在往这里写：它叫什么（电脑名）、它最新那一份什么时候
    public struct Other: Codable, Sendable, Equatable {
        public var name: String
        public var at: Date

        public init(name: String, at: Date) {
            self.name = name
            self.at = at
        }
    }

    /// GET：另一台多存了哪几条（备份整理第 11 张）：从备份里它最近那一份读出它的数据库，比出这台没有的；读不到回 502 说为什么。
    /// 答「已不用」时带 "merge": true，后台把这几条记成整理备份里选了恢复的整条收藏，连文件取回来
    public static let macsExtra = "/v1/backup/macs/extra"
    /// 确认框里列前几条
    public static let extraListed = 3

    /// 另一台叫什么、多存了几条、前几条（新存的在前）是哪个来源的什么；标题照整理备份的写法（TidyRecords.title）
    public struct Extra: Codable, Sendable, Equatable {
        public struct Item: Codable, Sendable, Equatable {
            public var source: String
            public var title: String

            public init(source: String, title: String) {
                self.source = source
                self.title = title
            }
        }

        public var name: String
        public var count: Int
        public var items: [Item]

        public init(name: String, count: Int, items: [Item]) {
            self.name = name
            self.count = count
            self.items = items
        }
    }

    public enum MacChoice: String, Codable, Sendable {
        /// 那台已不用：照常清理，它备份过、这台没有的列进整理备份
        case retired
        /// 两台都还在用：这台换一个新的资料库编号，各管各的
        case separate
    }
}

extension RestoreAPI {
    /// 开始还原时挑哪个资料库那一项（查找备份回了几个时带上；不带是最近那一份）
    public static let library = "library"

    /// 那里一个资料库的备份：最近一份是哪台 Mac 写的（升级前备份的没记，nil）、什么时候、多少文件多大
    public struct Mac: Codable, Sendable, Equatable {
        public var library: String
        public var name: String?
        public var time: Date
        public var files: Int?
        public var bytes: Int64?

        public init(library: String, name: String?, time: Date, files: Int? = nil, bytes: Int64? = nil) {
            self.library = library
            self.name = name
            self.time = time
            self.files = files
            self.bytes = bytes
        }
    }
}
