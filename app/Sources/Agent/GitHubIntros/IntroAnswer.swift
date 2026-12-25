import Foundation
import Shared

/// AI 写回来的介绍合不合要求（GitHub这条线第 08 张，照 HiGitHub 的核对搬）：能将就的将就（超长的标签、叫法丢掉那一个），
/// 不能将就的抛 Unfit 说清哪里不合格，整份不用。
struct IntroAnswer: Sendable, Equatable {
    /// 哪里不合格：再问一回时告诉它，还不行写给用户看
    struct Unfit: Error, Equatable {
        let why: String
    }

    var intro: ProjectIntro
    /// 放进哪个分类；拿不准、没问的是 nil
    let category: Int64?
    /// 标签表里没有、它觉得该有的标签；现有分类都放不下、它觉得该另开的分类。都只是建议
    var suggested: [String] = []
    var newCategory: String?

    /// 前后带了别的字、包在代码框里都认得出那个对象
    static func object(in reply: String) throws(Unfit) -> JSONValue {
        guard let open = reply.firstIndex(of: "{"), let close = reply.lastIndex(of: "}"), open < close,
              let said = try? JSONValue.parse(Data(reply[open...close].utf8)) else { throw Unfit(why: "返回的不是完整的 JSON 对象") }
        return said
    }

    /// 挑的用途标签：只认表里的。另提的只是建议，写长了的、表里已经有的丢掉就行
    static func pick(_ said: JSONValue, of table: [IntroPrompt.Tag]) throws(Unfit) -> TagPick {
        typealias Limits = IntroPrompt.Limits
        guard let picked = said["usageTags"].array else { throw Unfit(why: "用途标签不是一组内容") }
        let known = Set(table.map(\.name)), tags = texts(.array(picked))
        if let strange = tags.first(where: { !known.contains($0) }) { throw Unfit(why: "用途标签「\(strange)」不在标签表里") }
        guard tags.count <= Limits.tags else { throw Unfit(why: "用途标签写了 \(tags.count) 个，最多 \(Limits.tags) 个") }
        let have = Set(table.map { TagRecords.key($0.name) })
        let suggested = texts(said["suggestedTags"]).filter { $0.count <= Limits.suggestedLength && !have.contains(TagRecords.key($0)) }
        return TagPick(tags: tags, suggested: Array(suggested.prefix(Limits.suggested)))
    }

    static func read(_ reply: String, of material: IntroPrompt.Material) throws(Unfit) -> IntroAnswer {
        let said = try object(in: reply)
        typealias Limits = IntroPrompt.Limits
        let line = try chinese("一句话", said["oneLine"], Limits.line)
        let about = try chinese("是什么", said["detailedSummary"], Limits.about)
        let abilities = try list("能做什么", said["capabilities"], Limits.points, each: Limits.ability)
        let scenes = try list("什么时候用得上", said["scenarios"], Limits.points, each: Limits.scene)

        let forms = IntroPrompt.forms.filter { form in said["usage"]["forms"].array?.contains(.string(form)) == true }
        guard !forms.isEmpty else { throw Unfit(why: "「怎么用上」没写是什么形态，要从 \(IntroPrompt.forms.joined(separator: "、")) 里选") }
        guard case .bool(let selfHost) = said["usage"]["selfHost"], case .bool(let needsKey) = said["usage"]["needsKey"] else {
            throw Unfit(why: "「怎么用上」没写清要不要自行部署、要不要填密钥")
        }

        // 叫法只给搜索补漏，写多了、写长了的丢掉就行；一个能用的都没有才算不合格
        let name = (material.name.split(separator: "/").last.map(String.init) ?? material.name).lowercased()
        let aliases = Array(texts(said["aliases"]).filter { $0.count <= Limits.aliasLength && $0.lowercased() != name }.prefix(Limits.aliases))
        guard !aliases.isEmpty else { throw Unfit(why: "「别人会怎么叫它」没有一个能用的叫法") }

        let picked = try pick(said, of: material.tags)

        let license = material.license?.lowercased()
        let tech = texts(said["techTags"]).filter { $0.count <= Limits.techLength && $0.lowercased() != license }
        guard (1...Limits.tech).contains(tech.count) else { throw Unfit(why: "技术标签要 1 到 \(Limits.tech) 个，能用的有 \(tech.count) 个") }

        var category: Int64?
        if !material.categories.isEmpty, said["categoryId"] != .null {
            let id = said["categoryId"].string.flatMap { Int64($0) } ?? said["categoryId"].int
            guard let id, material.categories.contains(where: { $0.id == id }) else { throw Unfit(why: "分类不在分类表里") }
            category = id
        }
        let wanted = said["newCategory"].string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let fits = category == nil && !material.categories.isEmpty && isChinese(wanted) && wanted.count <= Limits.newCategory
            && !material.categories.contains { $0.path.components(separatedBy: " / ").last == wanted }
        return IntroAnswer(intro: ProjectIntro(line: line, about: about, abilities: abilities, scenes: scenes,
                                               usage: .init(forms: forms, selfHost: selfHost, needsKey: needsKey),
                                               aliases: aliases, tags: picked.tags, tech: tech), category: category,
                           suggested: picked.suggested, newCategory: fits ? wanted : nil)
    }

    /// 一组字：两头的空白去掉，空的、不分大小写重复的不要
    private static func texts(_ value: JSONValue) -> [String] {
        var seen: Set<String> = []
        return (value.array ?? []).compactMap(\.string).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    private static func chinese(_ name: String, _ value: JSONValue, _ length: ClosedRange<Int>) throws(Unfit) -> String {
        let text = value.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard length.contains(text.count) else {
            throw Unfit(why: "「\(name)」有 \(text.count) 个字，要求 \(length.lowerBound) 到 \(length.upperBound) 个字")
        }
        guard isChinese(text) else { throw Unfit(why: "「\(name)」中没有中文") }
        return text
    }

    private static func list(_ name: String, _ value: JSONValue, _ count: ClosedRange<Int>, each most: Int) throws(Unfit) -> [String] {
        let lines = texts(value)
        guard count.contains(lines.count) else {
            throw Unfit(why: "「\(name)」有 \(lines.count) 条不重复的内容，要求 \(count.lowerBound) 到 \(count.upperBound) 条")
        }
        for line in lines {
            guard line.count <= most else { throw Unfit(why: "「\(name)」中有一条 \(line.count) 个字，超过了 \(most) 个字：\(line)") }
            guard isChinese(line) else { throw Unfit(why: "「\(name)」中有一条不是中文：\(line)") }
        }
        return lines
    }

    private static func isChinese(_ text: String) -> Bool { text.unicodeScalars.contains { (0x3400...0x9FFF).contains($0.value) } }
}
