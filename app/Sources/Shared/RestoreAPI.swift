import Foundation

// 从备份还原（第 1 段第 30 张工单）用的路和回话的格式：网页经外框转给后台。
// 先「找一找」（check）：填备份在哪、备份密码，后台开那份备份看最近一份是什么时候的；再「开始」（start）同样的正文。
// 还原分三步：先拿回数据库（列表、设置马上能用），himind 后台重开一下换上；再从新到旧一批批下收藏里的文件；最后逐个核对。
// 正文：外接硬盘或文件夹 {kind: folder, path, backup_password}；服务器、对象存储照添加时那几项（不要 name）再加 backup_password。
// 备份密码叫 backup_password：服务器用密码登录时，password 是服务器的密码。密码、钥匙只进不出。
public enum RestoreAPI {
    /// GET 还原现在怎样
    public static let state = "/v1/backup/restore"
    /// POST 找一找那里有没有 himind 的备份、密码对不对：回 Checked
    public static let check = "/v1/backup/restore/check"
    /// POST 开始还原：回 Restore
    public static let start = "/v1/backup/restore/start"
    /// POST 暂停、接着（{"paused": true|false}）：回 Restore
    public static let pause = "/v1/backup/restore/pause"
    public static let paths: Set<String> = [state, check, start, pause]

    /// 找一找的结果：找到了是最近那一份什么时候的、多少文件多大；没找到 ok 是 false，message 说为什么，field 是填错的那一项（和 BackupAPI.Tested 一样）
    public struct Checked: Codable, Sendable, Equatable {
        public var ok: Bool
        public var message: String?
        public var field: String?
        public var time: Date?
        public var files: Int?
        public var bytes: Int64?
        /// 那里有几个资料库的备份（两台 Mac 写的，备份整理第 02 张，BackupMacs.swift）：各一项，最近备份的在前；只有一个不写
        public var macs: [Mac]?

        public init(ok: Bool, message: String? = nil, field: String? = nil, time: Date? = nil, files: Int? = nil, bytes: Int64? = nil, macs: [Mac]? = nil) {
            self.ok = ok
            self.message = message
            self.field = field
            self.time = time
            self.files = files
            self.bytes = bytes
            self.macs = macs
        }
    }

    /// 正文里备份密码那一项（服务器用密码登录时 password 是服务器的）
    public static let backupPassword = "backup_password"

    public struct Restore: Codable, Sendable, Equatable {
        public enum Phase: String, Codable, Sendable {
            /// 没在还原（blocked 说为什么不能还原：资料库不空）
            case idle
            /// 正在拿回数据库
            case database
            /// 数据库拿回来了，等后台重开换上
            case restart
            /// 正在下收藏里的文件（done / total 个文件夹）
            case files
            /// 正在逐个核对
            case verify
            /// 还原好了（mismatched 是对不上的几个）
            case done
            /// 拿回数据库没成（message 说为什么）：资料库原样没动，改好了再点一次「从备份还原」。下文件时断了不算这个，照旧是 files、message 说为什么、过一会儿自己再试
            case failed
        }

        public var phase: Phase
        public var blocked: String?
        public var snapshotTime: Date?
        public var done: Int
        public var total: Int
        public var paused: Bool
        public var message: String?
        public var mismatched: Int?
        /// 拿回数据库时下到几成（0～1；别的时候不写）
        public var fraction: Double?

        public init(phase: Phase, blocked: String? = nil, snapshotTime: Date? = nil, done: Int = 0, total: Int = 0, paused: Bool = false,
                    message: String? = nil, mismatched: Int? = nil, fraction: Double? = nil) {
            self.phase = phase
            self.blocked = blocked
            self.snapshotTime = snapshotTime
            self.done = done
            self.total = total
            self.paused = paused
            self.message = message
            self.mismatched = mismatched
            self.fraction = fraction
        }
    }
}
