import Foundation

// 设置「备份」（第 1 段第 27 张工单起，施工地图「这一版先支持哪些备份目的地」「restic 和 rclone 怎么装进 himind」）：
// 一个备份密码所有目的地共用，存在钥匙串里、从不回给网页。目的地三种：外接硬盘或本机文件夹、自己的服务器或 NAS（SFTP）、
// 对象存储（阿里云 OSS、腾讯云 COS、别的 S3 兼容的；第 28 张）。服务器的密码、对象存储的钥匙也只进钥匙串，不进资料库、不回给网页。
// 「立即备份」先给数据库拍一份完整一致的快照，再交给 restic 加密、只传新增和变化的部分；模型、运行环境、缓存不备份。
// 自动备份（第 29 张）：默认每小时，规矩在 Schedule；过期的旧版本照 keep 每周清一回；某个目的地 3 天没备份成，设置里那一行标黄，系统通知一回。
// 恢复演练（第 30 张）：每个目的地每月一回，接在成功的备份后面（也能手动点）：抽查一部分备份数据，再随机还原几个文件和本机的逐个字节对；没通过照「3 天没备份成」那样标黄、通知一回。
// 改备份密码（第 30 张）：输旧密码、新密码，连着的目的地当场换成新的（restic key passwd）；没连着的记着它还是旧密码（oldPassword），连上以后备份前自动换。
// 网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的。网页那边照同一份写（web/src/bridge），样例在 app/Tests/Samples/WindowMessages.json。
public enum BackupAPI {
    /// GET 现在怎样，回 Backup
    public static let state = "/v1/backup"
    /// POST 设备份密码：正文 {"password": "…"}；只能设一次（已经设过回 409），回 Backup
    public static let password = "/v1/backup/password"
    /// POST 改备份密码（第 30 张）：正文 {"old": "…", "new": "…"}；旧密码不对、新的太短、和旧的一样 400；正在备份、正在还原 409。
    /// 钥匙串里马上换成新的，在后面一个个目的地换（running 的 phase 是 password），马上回 Backup
    public static let changePassword = "/v1/backup/password/change"
    /// POST 添加目的地，回 Backup；不成 400 说为什么（填错了是哪一项）。正文照种类（name 不写照地方起）：
    /// - 文件夹 {"kind": "folder", "path": "<选的文件夹>", "name"}：在选的文件夹里建好 himind备份（那里已经有一份时核对密码对不对）
    /// - 服务器 {"kind": "sftp", "host", "port", "user", "login": "key"|"password", "password"（login 是 password 时）, "folder", "name"}
    /// - 对象存储 {"kind": "s3", "provider": "aliyun"|"tencent"|"other", "region", "endpoint"（other 才要）, "bucket", "folder", "key_id", "secret", "name"}
    /// 服务器、对象存储先连一次：那里没有备份就建一份，有了核对密码
    public static let add = "/v1/backup/destinations"
    /// POST 测试连接：正文和添加服务器、对象存储一样（name 带了也不管），回 Tested；只看连不连得上、那里有没有备份，不建、不记
    public static let test = "/v1/backup/destinations/test"
    /// POST 移除目的地：正文 {"id": "…"}；那里的备份文件不删，回 Backup
    public static let remove = "/v1/backup/destinations/remove"
    /// POST 立即备份：正文 {}；开始了就回 Backup（running 里是进度）；已经在备份也照样回
    public static let run = "/v1/backup/run"
    /// POST 改什么时候自动备份（第 29 张）：正文是 Schedule，回 Backup
    public static let schedule = "/v1/backup/schedule"
    /// POST 一个目的地里有哪几份（历史版本，第 29 张）：正文 {"id": "…"}，回 History；连不上 400 说为什么
    public static let history = "/v1/backup/history"
    /// POST 恢复演练（第 30 张）：正文 {"id": "…"}；在后面做，马上回 Backup（running 的 phase 是 drill）；正在备份、正在演练回 409，硬盘没连上 400
    public static let drill = "/v1/backup/drill"
    public static let paths: Set<String> = [state, password, changePassword, add, test, remove, run, schedule, history, drill, macs, macsExtra]

    /// 备份密码至少、最多几个字
    public static let minPassword = 8
    public static let maxPassword = 200
    /// 在选的文件夹里 himind 建的那一层：选了硬盘最上面一层，备份文件也不撒一地
    public static let folderName = "himind备份"

    public enum Kind: String, Codable, Sendable {
        /// 外接硬盘或本机文件夹
        case folder
        /// 自己的服务器或 NAS（SFTP）
        case sftp
        /// 对象存储（S3 兼容的）
        case s3
    }

    /// 对象存储是哪家的：阿里云、腾讯云只要选地域，别的要填地址（Endpoint）
    public enum Provider: String, Codable, Sendable {
        case aliyun, tencent, other
    }

    /// 服务器怎么登录：这台 Mac 的 SSH 钥匙（~/.ssh 里的、钥匙串里的），或者密码
    public enum Login: String, Codable, Sendable {
        case key, password
    }

    /// 服务器在哪（不含密码）
    public struct Server: Codable, Sendable, Equatable {
        public var host: String
        public var port: Int
        public var user: String
        public var login: Login
        /// 备份放在服务器上哪个文件夹：/ 开头是完整路径，不是的从登录后的家目录算
        public var folder: String

        public init(host: String, port: Int, user: String, login: Login, folder: String) {
            self.host = host
            self.port = port
            self.user = user
            self.login = login
            self.folder = folder
        }
    }

    /// 对象存储在哪（不含钥匙）
    public struct Bucket: Codable, Sendable, Equatable {
        public var provider: Provider
        /// 地域：阿里云 cn-hangzhou 这种，腾讯云 ap-guangzhou 这种；别的家可以不写
        public var region: String
        /// 别的家的地址，比如 https://<账户>.r2.cloudflarestorage.com；阿里云、腾讯云照地域算，不用写
        public var endpoint: String?
        public var bucket: String
        /// 存储桶里放在哪个文件夹（默认 himind）
        public var folder: String

        public init(provider: Provider, region: String, endpoint: String?, bucket: String, folder: String) {
            self.provider = provider
            self.region = region
            self.endpoint = endpoint
            self.bucket = bucket
            self.folder = folder
        }
    }

    /// 测试连接的结果：通没通、给人看的一句、填错的是哪一项（正文里的字段名；说不准是哪一项不写）
    public struct Tested: Codable, Sendable, Equatable {
        public var ok: Bool
        public var message: String
        public var field: String?

        public init(ok: Bool, message: String, field: String? = nil) {
            self.ok = ok
            self.message = message
            self.field = field
        }
    }

    /// 服务器的文件夹、对象存储里的文件夹不写时用这个
    public static let remoteFolder = "himind"

    /// 什么时候自动备份（第 29 张，施工地图「这一版先支持哪些备份目的地」）：默认每小时；也能每隔几小时、每天几点、电脑空闲时、只手动。
    /// 勾了只在插电时，用电池时不自动备份（点「立即备份」不管）
    public struct Schedule: Codable, Sendable, Equatable {
        public enum Mode: String, Codable, Sendable {
            /// 每隔几小时（hours）
            case hours
            /// 每天几点（hour）
            case daily
            /// 电脑空闲时（10 分钟没人动，两回之间至少隔 1 小时，一直有人用也一天一回）
            case idle
            /// 只手动
            case manual
        }

        public var mode: Mode
        /// 每隔几小时：只能是 everyHours 里的
        public var hours: Int
        /// 每天几点（整点，0～23）
        public var hour: Int
        public var onlyOnPower: Bool

        public init(mode: Mode, hours: Int = 1, hour: Int = 12, onlyOnPower: Bool = false) {
            self.mode = mode
            self.hours = hours
            self.hour = hour
            self.onlyOnPower = onlyOnPower
        }

        /// 没改过时：每小时一回，用电池也备份
        public static let standard = Schedule(mode: .hours)
        public static let everyHours = [1, 2, 3, 6, 12]
    }

    /// 一份备份（历史版本）：restic 给它起的短编号、什么时候备份的、那时候一共多少文件多大（读不出来不写）
    public struct Version: Codable, Sendable, Equatable {
        public var id: String
        public var time: Date
        public var files: Int?
        public var bytes: Int64?

        public init(id: String, time: Date, files: Int? = nil, bytes: Int64? = nil) {
            self.id = id
            self.time = time
            self.files = files
            self.bytes = bytes
        }
    }

    public struct History: Codable, Sendable, Equatable {
        /// 新的在前
        public var versions: [Version]

        public init(versions: [Version]) {
            self.versions = versions
        }
    }

    /// 保留几份（规格的默认，这一版不能改）：最近 24 个小时里每小时留一份、30 天每天一份、12 周每周一份、24 个月每月一份，每周清一回过期的
    public static let keep: [(String, Int)] = [("hourly", 24), ("daily", 30), ("weekly", 12), ("monthly", 24)]

    public enum Result: String, Codable, Sendable {
        case ok
        /// 备份好了，但有些文件读不到（没进这一份）
        case partial
        case failed
    }

    public struct Destination: Codable, Sendable, Equatable {
        public var id: String
        public var kind: Kind
        public var name: String
        /// 备份在哪（给人看的）：文件夹是那份备份的完整路径（选的文件夹里的 himind备份），服务器是「用户@地址:文件夹」，对象存储是「存储桶/文件夹 · 地址」
        public var location: String
        /// 现在连着没有（外接硬盘拔了是 false；服务器、对象存储不先去问，算连着，备份时连不上再说）
        public var reachable: Bool
        /// 上次备份完（成没成都算）是什么时候、结果怎样；还没备份过都不写
        public var lastAt: Date?
        public var lastResult: Result?
        /// 给人看的一句：失败的原因、有几个文件读不到
        public var lastMessage: String?
        /// 上次传了多少字节（加密压缩以后，只算新增和变化的）、新增和变了的文件几个
        public var lastAdded: Int64?
        public var lastFiles: Int?
        /// 上次备份成（含有些文件读不到的）是什么时候（第 29 张）；还没成过不写
        public var lastOkAt: Date?
        /// 好久没备份成了（3 天，还没成过从添加的时候算；只手动的不算）：设置里那一行标黄（第 29 张）
        public var stale: Bool
        /// 上回恢复演练的结果（第 30 张）；还没演练过不写
        public var drill: Drill?
        /// 改了备份密码时没连着，这里还是旧密码（第 30 张）：连上以后备份前自动换成新的
        public var oldPassword: Bool
        /// 上回从这里删除的结果（备份整理第 06 张）；没删过不写
        public var erased: Erased?
        /// 另一台 Mac 也在往这里写这个资料库（备份整理第 02 张，BackupMacs.swift）：清理停着，等用户答；没有不写
        public var other: Other?

        public init(id: String, kind: Kind, name: String, location: String, reachable: Bool, lastAt: Date? = nil, lastResult: Result? = nil,
                    lastMessage: String? = nil, lastAdded: Int64? = nil, lastFiles: Int? = nil, lastOkAt: Date? = nil, stale: Bool = false, drill: Drill? = nil,
                    oldPassword: Bool = false, erased: Erased? = nil, other: Other? = nil) {
            self.id = id
            self.kind = kind
            self.name = name
            self.location = location
            self.reachable = reachable
            self.lastAt = lastAt
            self.lastResult = lastResult
            self.lastMessage = lastMessage
            self.lastAdded = lastAdded
            self.lastFiles = lastFiles
            self.lastOkAt = lastOkAt
            self.stale = stale
            self.drill = drill
            self.oldPassword = oldPassword
            self.erased = erased
            self.other = other
        }
    }

    /// 一回从备份删除（备份整理第 06 张）
    public struct Erased: Codable, Sendable, Equatable {
        public var at: Date
        /// 删掉几个文件、腾出多少字节（没量到不写）
        public var files: Int
        public var bytes: Int64?

        public init(at: Date, files: Int, bytes: Int64? = nil) {
            self.at = at
            self.files = files
            self.bytes = bytes
        }
    }

    /// 一回恢复演练（第 30 张）：抽查 drillSubset 的备份数据，再从最近一份里随机还原最多 drillFiles 个文件（每个不超过 drillMaxBytes）和本机的逐个字节对。
    /// 备份以后本机改过的文件不拿来对（对不上也不怪备份）
    public struct Drill: Codable, Sendable, Equatable {
        /// 什么时候做完的
        public var at: Date
        public var ok: Bool
        /// 还原了几个文件来对（备份里还没有能对的文件时是 0）
        public var files: Int
        /// 没通过时说为什么：抽查出备份数据坏了、哪几个文件对不上、连不上
        public var message: String?

        public init(at: Date, ok: Bool, files: Int, message: String? = nil) {
            self.at = at
            self.ok = ok
            self.files = files
            self.message = message
        }
    }

    /// 恢复演练抽查多少备份数据、还原几个文件、每个最大多少（大视频不拿来对：从服务器、对象存储下太费流量）
    public static let drillSubset = "5%"
    public static let drillFiles = 20
    public static let drillMaxBytes: Int64 = 32 * 1024 * 1024

    /// 正在备份：先给数据库拍快照，再一个个目的地传；传完到了清过期旧版本的时候（每周一回），接着清（prune，第 29 张）；
    /// 到了恢复演练的时候（每月一回）、或者点了「恢复演练」，演练那个目的地（drill，第 30 张）；
    /// 改了备份密码，把那个目的地换成新密码（password，第 30 张；还是旧密码的目的地备份前也先换）；
    /// 备份成了、有到了期限要删的，从那个目的地删掉（erase，备份整理第 06 张）
    public struct Running: Codable, Sendable, Equatable {
        public enum Phase: String, Codable, Sendable {
            case snapshot, upload, prune, drill, password
            /// 照「整理备份」里定的，从备份取回来（备份整理第 05 张）
            case restore
            /// 到了期限的从备份删除（备份整理第 06 张）
            case erase
        }

        public var phase: Phase
        /// 正在传到、正在清、正在演练、正在换密码的是哪个目的地（拍快照时、刚开始换密码还没轮到哪个时不写）
        public var destination: String?
        /// 这个目的地传到几成（0～1）
        public var fraction: Double
        /// 还要多少秒（restic 估的；估不出来不写）
        public var secondsLeft: Int?

        public init(phase: Phase, destination: String? = nil, fraction: Double = 0, secondsLeft: Int? = nil) {
            self.phase = phase
            self.destination = destination
            self.fraction = fraction
            self.secondsLeft = secondsLeft
        }
    }

    public struct Backup: Codable, Sendable, Equatable {
        /// 设过备份密码没有（密码本身从不回给网页）
        public var password: Bool
        public var destinations: [Destination]
        public var running: Running?
        /// 什么时候自动备份（第 29 张）
        public var schedule: Schedule
        /// 下次大约什么时候自动备份（连着的目的地里最早的，早于现在就是马上）；只手动的、没有连着的目的地时不写
        public var nextAt: Date?
        /// 这会儿用着电池（勾了只在插电时，就先不自动备份）
        public var onBattery: Bool
        /// 备份和本机哪里不一样，各有几条（备份整理第 05 张）；一处都没有不写
        public var tidy: TidyAPI.Counts?

        public init(password: Bool, destinations: [Destination], running: Running? = nil, schedule: Schedule = .standard, nextAt: Date? = nil, onBattery: Bool = false,
                    tidy: TidyAPI.Counts? = nil) {
            self.password = password
            self.destinations = destinations
            self.running = running
            self.schedule = schedule
            self.nextAt = nextAt
            self.onBattery = onBattery
            self.tidy = tidy
        }
    }
}
