import Foundation

/// 聊着整理时 [1] [2] 各是哪条收藏（知识库第 42 张）：旧页引着的先编，再是要整理的、沾边的、说着说着提到的，同一条只有一个号
struct KeepNumbers: Equatable, Sendable {
    private(set) var keys: [String] = []

    @discardableResult
    mutating func add(_ key: String) -> Int {
        if let at = keys.firstIndex(of: key) { return at + 1 }
        keys.append(key)
        return keys.count
    }

    subscript(_ number: Int) -> String? { keys.indices.contains(number - 1) ? keys[number - 1] : nil }
    func mark(_ key: String) -> String { keys.firstIndex(of: key).map { "[\($0 + 1)]" } ?? "" }

    /// 它说的话给他看：[1] 换成点得开的小数字，没有这一号的、写着 [补] 的去掉
    func shown(_ text: String) -> String {
        text.replacing(/\[\^?\s*(?:[0-9]+|补)(?:\s*[,，、]\s*(?:[0-9]+|补))*\s*\]/) { found in
            found.output.matches(of: /[0-9]+/).compactMap { Int($0.output).flatMap { self[$0] } }.map { AssistantCites.Cite(key: $0).mark }.joined()
        }
    }

    /// 说过的话再交给它：小数字换回号
    func told(_ text: String) -> String { AssistantCites.replaced(text) { mark($0.key) } }
}
