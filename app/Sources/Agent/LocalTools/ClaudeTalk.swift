import Foundation
import Shared

// 和 Claude Code 开着说（助手第 02 张）：开关和问一句的一样（ClaudePrint.arguments），多一个「话也一行行给」；
// 一句话是一行 JSON，它答完给一行 result，程序不退，等下一行。2026-12-30 用 2.1.358 试过：头一句 2 秒，后面各约 1 秒，前面说过的记得。
extension ClaudePrint {
    static let talking = ["--input-format", "stream-json"]

    /// 说给它的一句，带图的图跟在字后面
    static func line(_ text: String, _ pictures: [AIClient.Picture] = []) throws -> Data {
        let shown = pictures.map {
            ["type": "image", "source": ["type": "base64", "media_type": $0.type, "data": $0.data.base64EncodedString()]] as [String: Any]
        }
        let content: Any = pictures.isEmpty ? text : [["type": "text", "text": text] as [String: Any]] + shown
        let line: [String: Any] = ["type": "user", "message": ["role": "user", "content": content] as [String: Any]]
        return try JSONSerialization.data(withJSONObject: line, options: [.withoutEscapingSlashes]) + Data("\n".utf8)
    }

    final class Wire: LocalTalkWire, @unchecked Sendable {
        let arguments: [String]
        let environment = ClaudePrint.environment
        let feed = ProgramRun.Feed()
        private let maxText: Int
        private let lock = NSLock()
        /// 正在答的这一句
        private var answering: Stream?

        /// 规矩写进这一回的文件夹（只有自己读得到），不放进别的程序看得到的参数
        init(rules: String, model: String?, effort: AIModelAPI.Effort?, folder: URL, maxText: Int) throws {
            let file = folder.appending(path: "himind-system.txt")
            try Data(rules.utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            arguments = ClaudePrint.arguments(systemFile: file, model: model, effort: effort) + ClaudePrint.talking
            self.maxText = maxText
        }

        func ask(_ text: String, heard: @escaping AIClient.Heard) {
            lock.withLock { answering = Stream(maxText: maxText, said: heard) }
            guard let line = try? ClaudePrint.line(text) else { return }
            feed.send(line)
        }

        func hear(_ line: String) -> LocalTalkHeard {
            guard let stream = lock.withLock({ answering }) else { return .nothing }
            let verdict = stream.hear(line), reply = stream.result
            if verdict == .enough { return .answered(.failure(LocalExchangeWords.tooLong("Claude Code")), open: false) }
            guard reply.ended else { return verdict == .progress ? .progress : .nothing }
            lock.withLock { answering = nil }
            if !reply.failed, let text = reply.text { return .answered(LocalExchangeWords.reply(text, "Claude Code"), open: true) }
            let still = ProgramRun.Output(status: 0, out: "", err: "")
            return .answered(.failure(ClaudePrint.failure(reply, still) ?? LocalExchangeWords.exited("Claude Code", still)), open: false)
        }

        func gone(_ output: ProgramRun.Output) -> AIClient.Failure {
            ClaudePrint.failure(lock.withLock { answering }?.result ?? .init(), output) ?? LocalExchangeWords.exited("Claude Code", output)
        }
    }
}
