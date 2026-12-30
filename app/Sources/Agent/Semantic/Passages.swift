import Foundation

// 一条收藏切成几段去算向量（搜索第 05 张，规格「一条收藏切成几段算」：怎么切 AI 定，等搜索第 01 张攒了考题再回头考）。
// 各来源的适配器挑出哪些是正文、哪些是评论（X 的在 XPassages），这里只管切：
// - 一段最多 maxCharacters 个字（一个汉字、一个字母都算一个）：太长了意思冲淡，「讲到某件事」的那一小段搜不出来，模型也算得慢；
//   长的先照空行、换行切，还长就照句号这些句子的结尾切，一句都放不下的硬切。
// - 正文的每一块（第一条和推文串、长文、引用、译文、每个视频的文字）各自成段，长的切成几段；
// - 评论一条条攒成段（一段放得下就接着放），最多 maxComments 段：几百条评论的收藏也不会算上几百回、占上几 MB；
// - 去掉空白不到 minCharacters 个字的不算（「👍」「哈哈」比不出什么意思）。
// 自动归类看的也是这几段（Library+Filing）；去算向量前还要再切短（shortened）。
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

    // MARK: - 算向量前再切短

    /// 去算向量的一小段最多几个字
    static let short = 250

    /// 算向量前再切短（搜索第 10 张）：一段 800 字里讲着好几件事，问其中一件时和哪段都不像。
    /// 拿公开长文出的 90 句问话量过：一篇讲十件不相干的事，问其中一件，排进前五的从 69 句到 88 句，够得上那条线的从 45 句到 88 句；
    /// 再短（150 字）没有更准，段数翻倍、答案还常被切到隔壁那段；每段前面带上篇名，量不出差别。
    /// 头一段太长时整段也留着、排最前：相近的项目照它比（SemanticIndex.heads）
    static func shortened(_ passages: [Contents.Passage]) -> [Contents.Passage] {
        passages.enumerated().flatMap { index, passage -> [Contents.Passage] in
            guard passage.media == nil, passage.text.count > short else { return [passage] }
            let small = split(passage.text, longest: short).map { Contents.Passage(text: $0, comment: passage.comment, page: passage.page) }
            return (index == 0 && !passage.comment ? [passage] : []) + small
        }
    }

    // MARK: - 切

    /// 一块字切成不超过 maxCharacters 的几段；太短的（空的）不要
    static func split(_ text: String) -> [String] { split(text, longest: maxCharacters) }

    private static func split(_ text: String, longest: Int) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.filter({ !$0.isWhitespace }).count >= minCharacters else { return [] }
        if trimmed.count <= longest { return [trimmed] }
        return pack(pieces(trimmed, longest), joiner: "\n", longest: longest).filter { $0.filter { !$0.isWhitespace }.count >= minCharacters }
    }

    /// 切成一块块都不超过 longest 的：先按行，太长的行按句子，太长的句子硬切
    private static func pieces(_ text: String, _ longest: Int) -> [String] {
        text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.flatMap { line in
            line.count <= longest ? [line] : sentences(line, longest).flatMap { hardSplit($0, longest) }
        }
    }

    /// 照句子的结尾切（结尾那个标点留在前一句里）
    private static func sentences(_ line: String, _ longest: Int) -> [String] {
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
        // 攒成不超过 longest 的几段（一句一段太碎）
        return pack(result, joiner: "", longest: longest).map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// 一块块照顺序攒成不超过 longest 的几段（中间隔着 joiner）；最多 most 段，后面放不下的不要
    private static func pack(_ pieces: [String], joiner: String, longest: Int = maxCharacters, most: Int = .max) -> [String] {
        var packed: [String] = []
        for piece in pieces {
            if let last = packed.last, last.count + joiner.count + piece.count <= longest {
                packed[packed.count - 1] = last + joiner + piece
            } else if packed.count < most {
                packed.append(piece)
            } else {
                break
            }
        }
        return packed
    }

    private static func hardSplit(_ text: String, _ longest: Int) -> [String] {
        guard text.count > longest else { return [text] }
        var result: [String] = []
        var rest = Substring(text)
        while !rest.isEmpty {
            result.append(String(rest.prefix(longest)))
            rest = rest.dropFirst(longest)
        }
        return result
    }
}
