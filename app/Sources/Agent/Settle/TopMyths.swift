import Foundation

/// 「常见误解」一条两行，第二行「凭：「……」」抄材料里的原字：真有人这么说过、信过，或者就是写着说错了的那一句。
/// 对得上的留下、去掉第二行；抄不出来的、抄的是以前这样后来变了的，整条不要：那是它自己想出来的反面。
enum TopMyths {
    /// 一句话里有这些字的，说的是有人这么说、这么信
    private static let signs = ["有人", "听说", "据说", "以为", "误会", "误解", "误传", "误信", "担心", "都说", "常说", "传说", "流传", "说法", "谣", "不少人", "很多人", "许多人",
                                "大家", "人们", "过去认为", "以前认为", "一直认为", "普遍认为", "旧说", "说错", "不对", "错的", "有误", "推翻", "更正", "纠正", "其实"]

    static func kept(_ text: String, _ page: TopQuestion.Page) -> String {
        var kept: [String] = [], last: String?
        for line in text.split(whereSeparator: \.isNewline) {
            guard let said = line.wholeMatch(of: /[\s>*•-]*凭\s*[：:](.+)/)?.output.1 else {
                last = String(line)
                continue
            }
            if let myth = last, isSaid(String(said), page) { kept.append(myth) }
            last = nil
        }
        return kept.joined(separator: "\n")
    }

    private static func isSaid(_ quote: String, _ page: TopQuestion.Page) -> Bool {
        let quote = bare(quote)
        guard quote.count > 3 else { return false }
        func holds(_ texts: [String]) -> Bool { texts.contains { bare($0).contains(quote) } }
        if page.struck.contains(where: { $0.isWrong && holds([$0.text, $0.why]) }) { return true }
        return page.rows.contains { row in
            let text = [row.text, row.why].joined(separator: "\n")
            return holds([row.text, row.why, row.short ?? ""]) && (row.mark == .wrong || row.mark == .disputed || signs.contains(where: text.contains))
        }
    }

    private static func bare(_ text: String) -> String { PageNames.key(text).filter { $0.isLetter || $0.isNumber } }
}
