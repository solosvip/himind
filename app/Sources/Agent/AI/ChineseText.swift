import Foundation

// 一段字是不是中文（待定第 24 张）：X 给挂着长文的那条推文标「zxx」（没有字），长文正文是什么语言照字本身看；
// 转出来的视频文字要不要出「翻译」也照这个（待定第 29 张）。
// 汉字比别的文字的词多、又没有日文假名的算中文：英文这类按词数（连着的一串字母算一个词，不按字母数，免得「用 Swift 写的 API」
// 这种夹几个英文词的中文被判成外文）；数字、标点、空白、表情不算。日文汉字多但有假名，算外文。
enum ChineseText {
    static func isChinese(_ text: String) -> Bool { isChinese(text.unicodeScalars) }

    /// 只看一截的（提示词的名单一次几百条，长的只看开头）
    static func isChinese(_ scalars: some Sequence<Unicode.Scalar>) -> Bool {
        var han = 0
        var words = 0
        var inWord = false
        for scalar in scalars {
            // 英文、数字不用去查表：一次认几百条时快得多
            if scalar.isASCII {
                let letter = (0x61...0x7A).contains(scalar.value | 0x20)
                if letter, !inWord { words += 1 }
                inWord = letter
                continue
            }
            if isKana(scalar) { return false }
            if isHan(scalar) {
                han += 1
                inWord = false
            } else if scalar.properties.isAlphabetic {
                if !inWord { words += 1 }
                inWord = true
            } else {
                inWord = false
            }
        }
        return han > 0 && han > words
    }

    static func hasHan(_ text: String) -> Bool { text.unicodeScalars.contains(where: isHan) }

    static func hasKana(_ text: String) -> Bool { text.unicodeScalars.contains(where: isKana) }

    private static func isHan(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x4E00...0x9FFF, 0x3400...0x4DBF, 0x20000...0x2A6DF, 0xF900...0xFAFF: true
        default: false
        }
    }

    /// 平假名、片假名（含半角片假名）
    private static func isKana(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3040...0x309F, 0x30A0...0x30FF, 0x31F0...0x31FF, 0xFF66...0xFF9D: true
        default: false
        }
    }
}
