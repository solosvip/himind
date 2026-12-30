import Foundation

// 库里几页的名字和别的叫法，在一段字里出现了几回（工单 知识库 34）。
// 全角半角、大小写、繁体简体、中间的空白都不分。长的先认，被长名字占住的字不再算给短的（「红烧肉」不算「烧肉」）；
// 英文名要是一整个词：前后还连着同一种字符（字母连字母、数字连数字）的不算，「Qwen3.5」里的「Qwen」算。一个字的名字不认，哪儿都撞得上。
struct PageNames: Sendable {
    struct Name: Sendable {
        var text: String
        var pages: [String]
        fileprivate var flat: [Character]
    }

    /// 名字头两个字 → 这样开头的几个名字，长的在前
    private var heads: [String: [Name]] = [:]

    init(_ names: [(page: String, name: String)]) {
        var found: [String: Name] = [:]
        for one in names {
            let flat = Self.flat(one.name).characters, key = String(flat)
            guard flat.count > 1, found[key]?.pages.contains(one.page) != true else { continue }
            found[key, default: Name(text: one.name, pages: [], flat: flat)].pages.append(one.page)
        }
        for (key, name) in found { heads[String(key.prefix(2)), default: []].append(name) }
        for head in heads.keys { heads[head]?.sort { $0.flat.count > $1.flat.count } }
    }

    /// 出现过的几个名字各出现了几回
    func counts(in text: String) -> [(name: Name, times: Int)] {
        let (text, breaks) = Self.flat(text)
        var found: [[Character]: (name: Name, times: Int)] = [:], taken = 0
        for start in text.indices.dropLast() {
            guard let names = heads[String(text[start...(start + 1)])] else { continue }
            for name in names {
                let end = start + name.flat.count
                guard end > taken, end <= text.count, text[start..<end].elementsEqual(name.flat) else { continue }
                guard !Self.joined(text, breaks, at: start), !Self.joined(text, breaks, at: end) else { continue }
                found[name.flat, default: (name, 0)].times += 1
                taken = end
                break
            }
        }
        return Array(found.values)
    }

    /// 第 index 个字和前面那个是不是同一个英文词、同一个数里的
    private static func joined(_ text: [Character], _ breaks: Set<Int>, at index: Int) -> Bool {
        guard index > 0, index < text.count, !breaks.contains(index) else { return false }
        let (a, b) = (text[index - 1], text[index])
        return a.isASCII && b.isASCII && (a.isLetter && b.isLetter || a.isNumber && b.isNumber)
    }

    /// 比名字用的写法：和找知识时一样（FindWords.plain），再换成简体、去掉空白；breaks 是哪几个字前面本来有空白
    private static func flat(_ text: String) -> (characters: [Character], breaks: Set<Int>) {
        var characters: [Character] = [], breaks: Set<Int> = []
        for character in simplified(FindWords.plain(text)) {
            if character.isWhitespace { breaks.insert(characters.count) } else { characters.append(character) }
        }
        return (characters, breaks)
    }

    /// 两个名字是不是同一个，照这个比；kb_aliases 的 key 存的也是它
    static func key(_ name: String) -> String { String(flat(name).characters) }

    /// 繁体换成简体；换不了的照原样
    static func simplified(_ text: String) -> String { text.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? text }
}
