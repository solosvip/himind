import Foundation

// 转文字的语言（本地模型共享第 04 张）：OpenAI 的写法是两个字母（ISO 639-1：zh、en），本机的语音识别（Qwen3-ASR）认的是英文名（Chinese、English）。
// 照 mlx-audio 的 qwen3_asr 里那张表抄的（它支持的 30 种语言），不靠装的库版本自己换：交给模型前换成它认的，回话里再写回小写的英文名
// （OpenAI 的 verbose_json 写 "chinese" 这种）。几段字拼成整段时，中文、粤语、日语之间不加空格（两边都是拉丁字母的除外），别的加一个空格。
enum SpeechLanguages {
    static let names: [String: String] = [
        "ar": "Arabic", "cs": "Czech", "da": "Danish", "de": "German", "el": "Greek", "en": "English", "es": "Spanish", "fa": "Persian",
        "fi": "Finnish", "fil": "Filipino", "fr": "French", "hi": "Hindi", "hu": "Hungarian", "id": "Indonesian", "it": "Italian",
        "ja": "Japanese", "ko": "Korean", "mk": "Macedonian", "ms": "Malay", "nl": "Dutch", "pl": "Polish", "pt": "Portuguese",
        "ro": "Romanian", "ru": "Russian", "sv": "Swedish", "th": "Thai", "tl": "Filipino", "tr": "Turkish", "vi": "Vietnamese",
        "yue": "Cantonese", "zh": "Chinese",
    ]

    /// 不用空格隔开词的
    private static let unspaced: Set<String> = ["Chinese", "Cantonese", "Japanese"]

    /// 交来的 language 换成模型认的：zh、zh-CN、ZH 都是 Chinese；zh-yue 是 Cantonese；也认写全了的英文名（chinese）；不认识的是 nil
    static func name(for asked: String) -> String? {
        let key = asked.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "_", with: "-")
        if let name = names[key] { return name }
        let tags = key.split(separator: "-").map(String.init)
        if tags.count >= 2, tags[0] == "zh", tags[1] == "yue" { return "Cantonese" }
        if let first = tags.first, let name = names[first] { return name }
        return Set(names.values).first { $0.lowercased() == key }
    }

    /// 能写的两个字母（报错时列出来）
    static var codes: [String] {
        names.keys.filter { $0.count == 2 }.sorted()
    }

    /// 几段字拼成整段：language 是模型认的写法（整个文件听出来的那一种）
    static func joined(_ texts: [String], language: String?) -> String {
        let spaced = !unspaced.contains(language ?? "")
        var out = ""
        for text in texts.map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }) where !text.isEmpty {
            if let last = out.last, let first = text.first, spaced || (last.isLatinLetter && first.isLatinLetter) { out += " " }
            out += text
        }
        return out
    }
}

private extension Character {
    var isLatinLetter: Bool {
        isLetter && unicodeScalars.allSatisfy { ("A"..."Z").contains($0) || ("a"..."z").contains($0) || (0xC0...0x24F).contains($0.value) }
    }
}
