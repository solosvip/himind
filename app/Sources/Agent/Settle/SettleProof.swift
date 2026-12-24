import Foundation

/// 正文里的数、命令、网址，材料里找不找得到。写错一个数、编出一条命令，读的人照着做就错了，光看一遍又看不出来。
/// 只认得出「没有来处」；有来处、可说的不是这件事，它认不出。
struct SettleProof: Sendable {
    private var numerals: SettleNumerals
    /// 材料：空白压成一个，大小写、弯引号统一
    private let words: String
    /// 材料：只留字和数，比夹着汉字的那几样
    private let letters: String
    /// 材料里的网址，编过码的解开
    private let links: String

    /// counts：几处来源、几条收藏，这种数出来的数
    init(_ source: String, counts: [Int] = []) {
        numerals = SettleNumerals(source)
        numerals.add(counts.map(Double.init))
        words = Self.squeezed(source)
        letters = SettleText.letters(source)
        links = source.matches(of: Self.address).map { Self.link(String($0.output)) }.joined(separator: "\n")
    }

    private static var address: Regex<Substring> { /https?:\/\/[^\s）)」』”"'<>，。；、｜|`*]+/ }

    /// 没有来处的几样，照它写的样子。[^S12] 这种记号不算字
    func missing(in text: String) -> [String] {
        var found: [String] = []
        let text = text.replacing(/\[\^[^\]\s]+\]/, with: ""), lines = SettleText.fenced(text)
        var prose = lines.filter { !$0.inside }.map { String($0.line) }.joined(separator: "\n")
        // 提示词里的字不查，敲得进终端的那几行要查
        for line in lines where line.inside {
            if let command = Self.command(line.line), !stands(command) { found.append("`" + command + "`") }
        }
        for match in text.matches(of: Self.address) where !isKnown(String(match.output)) { found.append(String(match.output)) }
        prose = prose.replacing(/\]\([^)\s]*\)/, with: "] ").replacing(Self.address, with: " ")

        for match in prose.matches(of: /`([^`\n]+)`/) where !stands(String(match.output.1)) { found.append("`" + match.output.1 + "`") }
        prose = prose.replacing(/`[^`\n]+`/, with: " ")
        // 不写 https:// 的域名
        let site = /(?:[A-Za-z0-9-]+\.)+(?:com|cn|org|net|io|ai|dev|co|me|tv|cc|gov|edu|xyz|top|info|link|site|page|tech|fm|gg)(?![A-Za-z0-9-]|\.[A-Za-z0-9])/
        for match in prose.matches(of: site) where !isKnown(String(match.output)) { found.append(String(match.output)) }
        found += numerals.unknown(in: prose.replacing(site, with: " "))
        return found.reduce(into: []) { kept, one in if !kept.contains(one) { kept.append(one) } }
    }

    // MARK: - 命令

    private static let programs: Set<Substring> = [
        "brew", "npm", "npx", "pnpm", "yarn", "bun", "pip", "pip3", "pipx", "uv", "uvx", "curl", "wget", "git", "gh", "ollama", "sudo", "docker", "python",
        "python3", "claude", "codex", "defaults", "launchctl", "mkdir", "chmod", "ssh", "cargo", "rustup", "apt", "apt-get", "xcode-select", "ffmpeg", "yt-dlp",
        "conda", "xattr", "pmset", "tailscale",
    ]

    /// 代码块里敲得进终端的一行：$ 开头的，或者头一个词是认得的程序。行尾的 # 注解不算
    private static func command(_ line: some StringProtocol) -> String? {
        var text = line.trimmingCharacters(in: .whitespaces)
        let typed = text.hasPrefix("$ ")
        if typed { text = String(text.dropFirst(2)) }
        guard typed || text.split(separator: " ", maxSplits: 1).first.map(programs.contains) == true else { return nil }
        text = text.replacing(/\s+#\s.*$/, with: "").replacing(/\s*\\$/, with: "").trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : text
    }

    /// 命令、按钮、文件名：照原样找。夹着汉字的（系统设置 › 通用）只比字：中间的箭头、空格各写各的
    private func stands(_ piece: String) -> Bool {
        guard piece.contains(where: { $0.isLetter || $0.isNumber }) else { return true }
        if VerifyReader.chinese(piece) { return letters.contains(SettleText.letters(piece)) }
        return Self.stands(Self.squeezed(piece), in: words)
    }

    /// 整个地在里头，前后不接着别的字母、数：ollama.co 不算 ollama.com 里的一截
    private static func stands(_ piece: String, in text: String) -> Bool {
        let joins = { (letter: Character) in letter.isASCII && (letter.isLetter || letter.isNumber || letter == "_") }
        guard let first = piece.first, let last = piece.last else { return true }
        return text.ranges(of: piece).contains { range in
            if joins(first), range.lowerBound > text.startIndex, joins(text[text.index(before: range.lowerBound)]) { return false }
            guard joins(last), range.upperBound < text.endIndex else { return true }
            let next = text[range.upperBound], after = text.index(after: range.upperBound)
            return !joins(next) && next != "-" && !(next == "." && after < text.endIndex && joins(text[after]))
        }
    }

    private static func squeezed(_ text: String) -> String {
        text.lowercased().replacing(/[“”]/, with: "\"").replacing(/[‘’]/, with: "'").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    // MARK: - 网址

    /// 网址、单写的域名：域名和路径都要在材料里。写到半截、停在 / 上的也算
    private func isKnown(_ address: String) -> Bool {
        let link = Self.link(address)
        return Self.stands(link, in: links) || Self.stands(link, in: words)
    }

    /// 开头的 https://www.、末尾的斜杠和标点、# 后面那截都去掉
    private static func link(_ address: String) -> String {
        var text = (address.removingPercentEncoding ?? address).lowercased().replacing(/^https?:\/\/(?:www\.)?/, with: "")
        if let hash = text.firstIndex(of: "#") { text = String(text[..<hash]) }
        while let last = text.last, "/.,;:!?".contains(last) { text.removeLast() }
        return text
    }
}
