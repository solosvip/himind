import Foundation

// 一条收藏切成几段去算向量（搜索第 05 张，规格「一条收藏切成几段算」：怎么切 AI 定，等搜索第 01 张攒了考题再回头考）。
// 各来源的适配器挑出哪些是正文、哪些是评论（X 的在 XPassages），这里只管切：
// - 一段最多 maxCharacters 个字（一个汉字、一个字母都算一个）：太长了意思冲淡，「讲到某件事」的那一小段搜不出来，模型也算得慢；
//   长的先照空行、换行切，还长就照句号这些句子的结尾切，一句都放不下的硬切。
// - 正文的每一块（第一条和推文串、长文、引用、译文、每个视频的文字）各自成段，长的切成几段；
// - 评论一条条攒成段（一段放得下就接着放），最多 maxComments 段：几百条评论的收藏也不会算上几百回、占上几 MB；
// - 去掉空白不到 minCharacters 个字的不算（「👍」「哈哈」比不出什么意思）。
enum Passages {
    static let maxCharacters = 800
    static let minCharacters = 4
    static let maxComments = 8

    static func make(body: [String], comments: [String]) -> [Contents.Passage] {
        let main = body.flatMap(split).map { Contents.Passage(text: $0) }
        let packed = pack(comments.flatMap(split), joiner: "\n", most: maxComments)
        return main + packed.map { Contents.Passage(text: $0, comment: true) }
    }

    /// 分页的正文（PDF）：一页一页各自切，不跨页攒，每段记着第几页
    static func make(pages: [(number: Int?, text: String)]) -> [Contents.Passage] {
        pages.flatMap { page in split(page.text).map { Contents.Passage(text: $0, page: page.number) } }
    }

    /// 图片和视频画面（搜索第 07 张，推特这条线第 20 张定的）：每张图一段，每个视频、动图先占一段（算的时候每 2 秒截一张，一张一段）。
    /// 视频封面不算（下了的视频截帧算，没下的不算）；评论区里的标成评论。text 先空着：要等资料库看过文件下没下、多大才写上记号
    static func media(_ files: [Contents.File]) -> [Contents.Passage] {
        files.filter { !$0.poster && !$0.live }.map { file in
            let path = file.kind.folder + "/" + file.name
            return Contents.Passage(text: "", comment: file.comment, media: .init(kind: .init(file.kind), path: path))
        }
    }

    /// 一块字切成不超过 maxCharacters 的几段；太短的（空的）不要
    static func split(_ text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.filter({ !$0.isWhitespace }).count >= minCharacters else { return [] }
        if trimmed.count <= maxCharacters { return [trimmed] }
        return pack(pieces(trimmed), joiner: "\n").filter { $0.filter { !$0.isWhitespace }.count >= minCharacters }
    }

    /// 切成一块块都不超过 maxCharacters 的：先按行，太长的行按句子，太长的句子硬切
    private static func pieces(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.flatMap { line in
            line.count <= maxCharacters ? [line] : sentences(line).flatMap(hardSplit)
        }
    }

    /// 照句子的结尾切（结尾那个标点留在前一句里）
    private static func sentences(_ line: String) -> [String] {
        var result: [String] = []
        var current = ""
        for character in line {
            current.append(character)
            if "。！？!?；;".contains(character) || (character == "." && current.count > 1) {
                result.append(current)
                current = ""
            }
        }
        if !current.isEmpty { result.append(current) }
        // 攒成不超过 maxCharacters 的几段（一句一段太碎）
        return pack(result, joiner: "").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// 一块块照顺序攒成不超过 maxCharacters 的几段（中间隔着 joiner）；最多 most 段，后面放不下的不要
    private static func pack(_ pieces: [String], joiner: String, most: Int = .max) -> [String] {
        var packed: [String] = []
        for piece in pieces {
            if let last = packed.last, last.count + joiner.count + piece.count <= maxCharacters {
                packed[packed.count - 1] = last + joiner + piece
            } else if packed.count < most {
                packed.append(piece)
            } else {
                break
            }
        }
        return packed
    }

    private static func hardSplit(_ text: String) -> [String] {
        guard text.count > maxCharacters else { return [text] }
        var result: [String] = []
        var rest = Substring(text)
        while !rest.isEmpty {
            result.append(String(rest.prefix(maxCharacters)))
            rest = rest.dropFirst(maxCharacters)
        }
        return result
    }
}
