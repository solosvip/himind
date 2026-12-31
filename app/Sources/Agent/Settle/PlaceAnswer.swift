import Foundation

/// 「放哪」交回来的：一句说法一段（归到、为什么），后面跟着新主题 N、待归类的新格子 P、改了名的格子 W 各一段。
/// 这里只管读；和材料对不对得上，在 SettlePlan 里看。
struct PlaceAnswer: Sendable, Equatable {
    /// 归到哪
    enum Spot: Sendable, Equatable {
        /// 同一句、补充、相反 S12
        case hold(String, Knowledge.Relation)
        /// 放进 T3 › 水温，新建 N1 › 水温。fresh 是写了「新方面」的
        case facet(String, String, fresh: Bool)
        /// 待归类 W2、P1
        case cell(String)
        case skip
    }

    struct Line: Sendable, Equatable {
        /// 写的是第几句
        var number = 0
        /// 照抄的开头几个字
        var head: String
        var spot = ""
        var why = ""
    }

    /// 挂在哪；要开新分支的带着它叫什么、收什么
    struct Under: Sendable, Equatable {
        var code: String
        var branch: Trunk?
    }

    /// 一根想添的主干、一个要开的分支
    struct Trunk: Sendable, Equatable {
        var name: String
        var takes = ""
        var excludes = ""
    }

    var lines: [Line] = []
    /// N1、P1、W2 各写了哪几行
    var blocks: [String: [String: String]] = [:]

    static func read(_ answer: String) -> PlaceAnswer {
        var read = PlaceAnswer(), block: String?
        for line in SettleText.lines(answer) {
            if let match = line.wholeMatch(of: /([NPW]\d+)[\s：:*]*/) {
                let code = String(match.output.1)
                block = code
                read.blocks[code] = read.blocks[code] ?? [:]
            } else if let match = line.wholeMatch(of: /(\d{1,3})\s*[.、．)）]\s*(.*)/) {
                read.lines.append(.init(number: Int(match.output.1) ?? 0, head: SettleText.stripped(String(match.output.2))))
                block = nil
            } else if let (name, value) = SettleText.labelled(line, ["归到", "为什么", "名字", "挂在", "带上", "有关", "先叫", "还差", "靠近", "添主干"]) {
                if let block {
                    read.blocks[block]?[name] = value
                } else if let last = read.lines.indices.last {
                    if name == "归到" { read.lines[last].spot = value }
                    if name == "为什么" { read.lines[last].why = value }
                }
            }
        }
        return read
    }

    /// 照交回来的样子写回去：再问时带上
    var written: String {
        let said = lines.enumerated().map { "\($0 + 1). \($1.head)\n归到：\($1.spot)\n为什么：\($1.why)" }
        let more = blocks.keys.sorted(by: WriteAnswer.before).map { code in
            ([code] + (blocks[code] ?? [:]).sorted { $0.key < $1.key }.map { "\($0.key)：\($0.value)" }).joined(separator: "\n")
        }
        return said.joined(separator: "\n") + more.map { "\n\n" + $0 }.joined()
    }

    /// 归到这几个号的，各是第几句
    func numbers(on codes: Set<String>) -> Set<Int> {
        Set(lines.indices.filter { index in
            switch Self.spot(lines[index].spot) {
            case .facet(let code, _, _), .cell(let code): codes.contains(code)
            default: false
            }
        }.map { $0 + 1 })
    }

    /// 重写的几句、几段换上去：numbers 是要改的第几句，codes 是要改的 N、P、W。没点名的，它又交了一遍也不要；新编的号照收
    func replacing(_ numbers: Set<Int>, _ codes: Set<String>, with other: PlaceAnswer) -> PlaceAnswer {
        var merged = self
        for line in other.lines {
            // 只交几句时它可能从 1 重新编：抄的开头对得上哪一句，就是哪一句
            func alike(_ number: Int) -> Bool { lines.indices.contains(number - 1) && Self.start(lines[number - 1].head) == Self.start(line.head) }
            let number = alike(line.number) ? line.number : numbers.sorted().first(where: alike) ?? line.number
            if numbers.contains(number), lines.indices.contains(number - 1) { merged.lines[number - 1] = line }
        }
        for (code, block) in other.blocks where codes.contains(code) || blocks[code] == nil { merged.blocks[code] = block }
        return merged
    }

    private static func start(_ head: String) -> String { String(SettleText.letters(head).prefix(6)) }

    static func spot(_ value: String) -> Spot? {
        let value = value.replacing(/\s*[›>＞»→]\s*/, with: "›")
        if let match = value.prefixMatch(of: /(同一句|补充|相反)\s*(S\d+)/) {
            let relation: Knowledge.Relation = match.output.1 == "同一句" ? .same : match.output.1 == "补充" ? .adds : .against
            return .hold(String(match.output.2), relation)
        }
        if let match = value.prefixMatch(of: /(?:放进|新建)\s*([TN]\d+)\s*(?:（[^）]*）\s*)?›(新方面\s*[：:]?\s*)?(.+)/) {
            let name = noted(String(match.output.3))
            return name.isEmpty ? nil : .facet(String(match.output.1), name, fresh: match.output.2 != nil)
        }
        if let match = value.prefixMatch(of: /待归类\s*([WP]\d+)/) { return .cell(String(match.output.1)) }
        return value.hasPrefix("不上树") ? .skip : nil
    }

    /// 「挂在」那一行：A2，或者 A › 新分支：花草｜收：……｜不收：……
    static func under(_ value: String) -> Under? {
        guard let match = value.prefixMatch(of: /([A-Z]{1,2}\d*(?:\.\d+)?)/) else { return nil }
        let code = String(match.output.1), parts = SettleText.parts(value)
        guard let mark = parts[0].range(of: "新分支") else { return Under(code: code) }
        let name = parts[0][mark.upperBound...].drop { "：: ".contains($0) }
        return Under(code: code, branch: trunk([SettleText.stripped(String(name))] + parts.dropFirst()))
    }

    /// 「养花种菜｜收：土、肥｜不收：喝咖啡的事」
    static func trunk(_ parts: [String]) -> Trunk? {
        guard let name = parts.first.map(noted), !name.isEmpty else { return nil }
        let rule = { (key: String) in parts.lazy.compactMap { SettleText.value($0, key) }.first.map(unmarked) ?? "" }
        return Trunk(name: name, takes: rule("收"), excludes: rule("不收"))
    }

    /// 一行里写到的几个号：「W3、W5」
    static func codes(_ value: String?, _ letter: Character) -> [String] {
        (value ?? "").matches(of: /[A-Z]{1,2}\d*(?:\.\d+)?/).map { String($0.output) }.filter { letter == "*" || $0.first == letter }
    }

    /// 名字、收什么、不收什么里没有〔〕：有就是照抄了说明书标空位的，落单的半个也去掉
    static func unmarked(_ text: String) -> String {
        text.filter { !"〔〕".contains($0) }.trimmingCharacters(in: .whitespaces)
    }

    /// 名字后面隔着空格又补了一句（……）的，只要名字；外面套着「」的去掉
    static func noted(_ name: String) -> String {
        let name = unmarked(name.replacing(/[\s\u{3000}]+（.*/, with: ""))
        return name.hasPrefix("「") && name.hasSuffix("」") ? String(name.dropFirst().dropLast()) : name
    }
}
