import Foundation
import Shared

// 共享给本机其他程序的一个本地模型（docs/adr/0018）：每个本地模型说一样它是哪一类，就走那一类照 OpenAI 写法的标准接口
// （向量 /v1/embeddings、语音识别 /v1/audio/transcriptions）；模型列表、钥匙、开关、排队都不用各写一份。
// 加一个本地模型：写一个照这里说的、再照它那一类的说法（SharedEmbedder……）算的，放进 SharingServer 的 models 里。

/// 现在别的程序用不用得上：下好了、在 himind 里开着才行；不行的照实说（回 404 时写进 message）
enum SharedAvailability: Sendable, Equatable {
    case ready
    case notDownloaded
    /// 在下、停在半路、没下成
    case downloading
    /// 下好了，在 himind 的设置里关着
    case off
}

/// 模型列表里这个模型写什么（标准里没有的几样一般的程序会忽略，要用的程序读得到）
struct SharedCard: Sendable, Equatable {
    var version: String
    /// 下好的时候（模型列表的 created，秒）
    var created: Int
    /// 这会儿在不在内存里
    var loaded: Bool
    /// 干活时约占多少内存（字节）
    var memory: Int64
    /// 向量几维、一段最多多少个 token（只有向量模型有）
    var dimensions: Int?
    var maxInputTokens: Int?
}

protocol SharedModel: Sendable {
    /// 照 OpenAI 写法的模型名（Qwen3-VL-Embedding-2B）
    var id: String { get }
    /// 哪一类：走哪个标准接口（设置页也照它写「向量模型」「语音识别模型」）
    var kind: ModelSharingAPI.Kind { get }
    func availability() async -> SharedAvailability
    func card() async -> SharedCard
}

/// 向量一类：一回算一段（外来的一段一段排进这个模型的队，himind 的活能插在中间，见 ModelService.Who）
protocol SharedEmbedder: SharedModel {
    /// 算一段：instruction 是检索说明（和 himind 按意思搜时一样交给模型）；超过最长的抛 SharedTooLong，不截断
    func embed(_ text: String, instruction: String?) async throws -> (vector: [Float], tokens: Int)
}

/// 语音识别一类：交一个音频文件（mp3、m4a、wav……），拿回带时间的几段字。照 himind 转视频的那一套切段、一段一段排进这个模型的队，
/// 每段之间 himind 的活能插进来。language 是模型认的写法（「Chinese」），nil 由模型自己听；读不出声音的抛 SharedBadAudio
protocol SharedTranscriber: SharedModel {
    func transcribe(_ audio: URL, language: String?) async throws -> SharedTranscript
}

/// 转出来的：每段从第几秒到第几秒、说了什么；听出来（或交来）的语言；音频一共几秒
struct SharedTranscript: Sendable, Equatable {
    var segments: [ItemDetail.TranscriptSegment]
    var language: String?
    var duration: Double
}

/// 交来的音频读不出来（坏了、不是认得的格式、没有声音）：照「正文不对」回 400
struct SharedBadAudio: Error, Equatable {
    let reason: String
}

/// 一段太长：多少个 token、最多多少
struct SharedTooLong: Error, Equatable {
    let tokens: Int
    let limit: Int
}

/// 算到一半（排着、正在算）这个模型用不了了：用户在 himind 里关掉、删掉了
struct SharedUnavailable: Error, Equatable {
    let availability: SharedAvailability
}
