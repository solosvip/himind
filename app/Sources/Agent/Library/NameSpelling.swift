import Foundation

// 名字的拼音（作者，第 1 段第 14 张工单；分类，第 19 张工单）：作者目录、搜索面板、⌘K 里打拼音首字母能找到，作者目录按它分字母。
// 照系统的转写算（中文是拼音，别的文字是拉丁转写），网页那边不另算一份，两处对不上。
enum NameSpelling {
    /// 拼音（别的文字照系统的拉丁转写）每个词的头一个字母，和分在哪个字母下
    static func spell(_ name: String) -> (initials: String, letter: String) {
        let latin = name.applyingTransform(.toLatin, reverse: false)?.applyingTransform(.stripDiacritics, reverse: false) ?? name
        let words = latin.lowercased().split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        let initials = String(words.compactMap(\.first))
        let first = latin.uppercased().first { !$0.isWhitespace }
        let letter = first.flatMap { $0.isASCII && $0.isLetter ? String($0) : nil } ?? "#"
        return (initials, letter)
    }
}
