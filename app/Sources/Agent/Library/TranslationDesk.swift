import Foundation
import Synchronization

// 正在翻的那几条手上的草稿（TranslationDrafts）：模型那边认出一段就记进来，详情随时照它画。
// 写盘、告诉窗口「这一条变了」不是一段一回：头一段马上说，之后隔 rest 攒着说一回（模型写得快时一秒好几段，窗口跟着重画会忙不过来）。
// 同一条可以同时翻几回（正文、几条评论、视频的文字），各自开、各自关，都关了就不留在内存里，以文件夹里那份为准。
final class TranslationDesk: Sendable {
    static let rest = Duration.milliseconds(800)

    private struct Open {
        var parts: [String: Int] = [:]
        var texts: [String: String]
        /// 上回说是什么时候；下一回已经约好了没有
        var told: ContinuousClock.Instant?
        var waiting = false
    }

    private let state = Mutex<[Int64: Open]>([:])

    /// 手上的；这一条没在翻是 nil
    func drafts(_ item: Int64) -> TranslationDrafts? {
        state.withLock { all in all[item].map { TranslationDrafts(texts: $0.texts, running: Set($0.parts.keys)) } }
    }

    /// 开始翻一回；stored 是文件夹里存着的草稿
    func open(_ item: Int64, _ part: String, stored: @autoclosure () -> [String: String]) {
        state.withLock { all in
            var one = all[item] ?? Open(texts: stored())
            one.parts[part, default: 0] += 1
            all[item] = one
        }
    }

    /// 翻好了一段；回多久以后说一回，已经约好了的是 nil
    func keep(_ item: Int64, original: String, _ text: String) -> Duration? {
        state.withLock { all in
            guard var one = all[item] else { return nil }
            defer { all[item] = one }
            one.texts[TranslationDrafts.key(original)] = text
            guard !one.waiting else { return nil }
            one.waiting = true
            return one.told.map { max(.zero, Self.rest - (ContinuousClock.now - $0)) } ?? .zero
        }
    }

    /// 说了
    func told(_ item: Int64) {
        state.withLock { all in
            all[item]?.told = .now
            all[item]?.waiting = false
        }
    }

    /// 这几段存进正式的了
    func drop(_ item: Int64, _ originals: [String]) {
        state.withLock { all in
            for original in originals { all[item]?.texts[TranslationDrafts.key(original)] = nil }
        }
    }

    /// 这一回翻完了、停了
    func close(_ item: Int64, _ part: String) {
        state.withLock { all in
            guard let count = all[item]?.parts[part] else { return }
            all[item]?.parts[part] = count > 1 ? count - 1 : nil
            if all[item]?.parts.isEmpty == true { all[item] = nil }
        }
    }
}
