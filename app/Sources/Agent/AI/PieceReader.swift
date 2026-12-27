import Foundation
import Synchronization

// 边收边认译文（翻译一段段显示）：模型一点点写出 [{"id": …, "text": …}, …]，写完一项就当场认出一项，不等整段回话写完。
// 只看花括号配没配上（字符串里的不算），外面包的 ```、前面多说的话都不碍事；一项写到一半断了的不要。
// 整段回话到齐以后 Translator 照原来的读法再对一遍，这里漏认的那时补上。
final class PieceReader: Sendable {
    private struct State {
        var item: [UInt8] = []
        var depth = 0
        var quoted = false
        var escaped = false
        var texts: [String: String] = [:]
    }

    private let state = Mutex(State())
    private let found: @Sendable (String, String) -> Void

    /// found：认出一项就叫一回（编号、译文），同一个编号只叫一回
    init(_ found: @escaping @Sendable (String, String) -> Void) {
        self.found = found
    }

    /// 认出来的：编号 → 译文
    var texts: [String: String] { state.withLock { $0.texts } }

    /// 又来了一截
    func hear(_ said: String) {
        let fresh = state.withLock { state in
            said.utf8.compactMap { byte in Self.take(byte, &state) }
        }
        for (id, text) in fresh { found(id, text) }
    }

    private static func take(_ byte: UInt8, _ state: inout State) -> (String, String)? {
        if state.depth == 0 {
            guard byte == UInt8(ascii: "{") else { return nil }
            state.depth = 1
            state.item = [byte]
            return nil
        }
        state.item.append(byte)
        if state.quoted {
            if state.escaped {
                state.escaped = false
            } else if byte == UInt8(ascii: "\\") {
                state.escaped = true
            } else if byte == UInt8(ascii: "\"") {
                state.quoted = false
            }
            return nil
        }
        switch byte {
        case UInt8(ascii: "\""): state.quoted = true
        case UInt8(ascii: "{"): state.depth += 1
        case UInt8(ascii: "}"): state.depth -= 1
        default: break
        }
        guard state.depth == 0 else { return nil }
        guard let value = try? JSONValue.parse(Data(state.item)), let (id, text) = Translator.item(value), state.texts[id] == nil else { return nil }
        state.texts[id] = text
        return (id, text)
    }
}
