import Foundation

// 图里的字（图片文字第 01 张）：一条收藏里有哪些图、各认到哪了，叫后台认几张。用哪种方式认在 AIModelAPI 的 readPictures，
// 新存的自动认的开关在 SettingsAPI.Automatic.pictures。认好一张，窗口收到这一条变了，再来要一遍。
// 网页那边照同一份格式写（web/src/bridge/lib/pictureWords.ts），样例在 app/Tests/Samples/WindowMessages.json。
public enum PictureAPI {
    /// GET ?id=收藏编号，回 Pictures；没有这条收藏 404
    public static let pictures = "/v1/items/pictures"
    /// POST 认这几张（认过的再认一遍）：正文 Reading，回 Queued。设置里选了不使用、这一条标了「不给其他 AI 看」而认图要把图发出去的回 409，没有这几张图 404
    public static let read = "/v1/items/pictures/read"

    public static let paths: Set<String> = [pictures, read]

    public struct Picture: Codable, Sendable, Equatable {
        /// reading 排着、在认；done 认好了，text 空的是图上没有字；failed 没认成，problem 写为什么
        public enum State: String, Codable, Sendable { case reading, done, failed }

        /// 在收藏文件夹里叫什么
        public var file: String
        /// 第几张：和 内容.md 里写的图几一样；评论里的接在正文的后面数
        public var n: Int
        /// 窗口能读的地址；正在下、没下成的是 nil
        public var src: String?
        /// 没认过的是 nil
        public var state: State?
        public var text: String?
        public var problem: String?

        public init(file: String, n: Int, src: String?, state: State? = nil, text: String? = nil, problem: String? = nil) {
            self.file = file
            self.n = n
            self.src = src
            self.state = state
            self.text = text
            self.problem = problem
        }
    }

    public struct Pictures: Codable, Sendable, Equatable {
        public var id: Int64
        public var pictures: [Picture]

        public init(id: Int64, pictures: [Picture]) {
            self.id = id
            self.pictures = pictures
        }
    }

    public struct Reading: Codable, Sendable, Equatable {
        public var id: Int64
        public var files: [String]

        public init(id: Int64, files: [String]) {
            self.id = id
            self.files = files
        }
    }

    public struct Queued: Codable, Sendable, Equatable {
        public var queued: Int
        public init(queued: Int) { self.queued = queued }
    }
}
