import Foundation
import Shared

// 改了哪几处，写成字给助手看（助手第 07 张）：一处一行，带着第几处；他说「第二处不对」「把那条撤回来」照它认。
extension Library {
    /// 一回最多写几处；再多的只说还有多少
    static let mostTold = 40

    /// 刚改完的
    func told(_ rows: [EditRow], _ batch: Int64) throws -> String {
        return "改好了 \(rows.count) 处，记作 b\(batch)：\n" + (try told(rows, Self.nth(try counted(in: batch))))
    }

    func told(_ rows: [EditRow], _ nth: [Int64: Int] = [:], notes: [Int64: String] = [:]) throws -> String {
        let some = rows.prefix(Self.mostTold), items = Dictionary(uniqueKeysWithValues: try lookup(some.compactMap(\.item)).map { ($0.id, $0) })
        let sheet = try database.edits.sheet()
        let lines = some.map { row in
            let what = row.item.map { items[$0].map(Self.named) ?? "已经删掉的一条收藏" }
            let state: String? = switch row.state {
            case .done: nil
            case .undone: row.declined ? "他说不改" : row.batch == sheet ? "还没改" : "已撤回"
            case .unsure: "拿不准，没动" + (row.options.isEmpty ? "" : "，像是 \(row.options.map(\.path).joined(separator: "、"))")
            }
            let said = [what, row.edit?.said].compactMap(\.self).joined(separator: "："), note = notes[row.id].map { "照他标注的「\($0)」改的" }
            let notes = (row.edit?.notes ?? []) + [row.why, state, note].compactMap(\.self)
            return (nth[row.id].map { "\($0). " } ?? "- ") + said + notes.map { "（\($0)）" }.joined()
        }
        return lines.joined(separator: "\n") + (rows.count > some.count ? "\n……还有 \(rows.count - some.count) 处" : "")
    }

    /// 助手要看一批：b7
    func editForReader(_ id: Int64) throws -> String {
        guard let batch = try database.edits.batch(id) else { throw Rejection(status: 404, message: "没有 b\(id) 这一批改动") }
        let rows = try counted(in: id)
        // 多的一段段写全：读的那头照字数切开，接着要就给下一截
        let nth = Self.nth(rows), notes = try notesShown(in: id)
        return try header(batch, rows) + KnowledgeStore.chunks(rows, of: Self.mostTold).map { try told(Array($0), nth, notes: notes) }.joined(separator: "\n")
    }

    /// 第几处照这个数：收藏在前、分类自己的在后。窗口里分类的几处另写在最上面，他说「第三条」是数下面那几条收藏
    static func counted(_ rows: [EditRow]) -> [EditRow] { rows.filter { $0.item != nil } + rows.filter { $0.item == nil } }

    func counted(in batch: Int64) throws -> [EditRow] { Self.counted(try database.edits.batch(batch).map(listed) ?? []) }

    static func nth(_ counted: [EditRow]) -> [Int64: Int] { Dictionary(uniqueKeysWithValues: counted.enumerated().map { ($1.id, $0 + 1) }) }

    private func header(_ batch: EditRecords.Batch, _ rows: [EditRow]) throws -> String {
        let done = rows.filter { $0.state == .done }.count, time = LocalTime.minute(batch.beganAt, timeZone)
        // 每日检查：列着的还没动，等他点
        let how = batch.kind == .check ? "，himind 看出来像是不对的，写着「还没改」的还没有动。他叫你改哪几处，写 {\"redo\":\"b\(batch.id)\",\"only\":[\"第几处\"]}，都改的不写 only；"
            + "他说哪几处不用改，写 {\"undo\":\"b\(batch.id)\",\"only\":[\"第几处\"]}" : ""
        return "# \(batch.title)\n\(time)，一共 \(rows.count) 处，\(batch.kind == .check ? "改了" : "算数的") \(done) 处\(how)\n\n"
    }
}

extension Edit {
    /// 「影像 → 设计」「标了星」
    var said: String {
        func paths(_ places: [Place]) -> String { places.map(\.path).joined(separator: "、") }
        return switch self {
        case .filed(let refiled):
            "\(refiled.out.isEmpty ? (refiled.into.isEmpty ? "" : "放进") : paths(refiled.out.map(\.place)) + (refiled.into.isEmpty ? " 里拿出来" : " → "))"
                + paths(refiled.into.map(\.place))
        case .starred(let on): on ? "标了星" : "去掉了星"
        case .read(let on): on ? "标成读过" : "标成没读过"
        case .stowed(_, let to): to.at == nil ? "从废纸篓放回来" : "放进废纸篓"
        case .reason(let reason): "收藏原因\(reason.add ? "记上" : "去掉")「\(reason.name)」"
        case .made(let place, _): "新建分类「\(place.path)」"
        case .renamed(let place, let to): "分类「\(place.path)」改名为「\(to)」"
        case .noted(let place, _, let to): "分类「\(place.path)」的说明" + (to.map { "改成：\($0)" } ?? "删掉了")
        case .moved(let moved): "分类「\(moved.place.name)」挪到\(moved.to.map { "「\($0.path)」下面" } ?? "最上层")"
        case .merged(let merged): "分类「\(merged.snapshot.name)」并进「\(merged.into.path)」，搬过去 \(merged.moved.count) 条"
        case .removed(let place, let snapshot): "删掉分类「\(place.path)」，里面原来有 \(snapshot.members.count) 条"
        case .known(let known): known.summary
        case .prompted(let one): one.summary
        }
    }

    /// 只给助手看的几样：编号、凭哪一句
    var notes: [String] {
        switch self {
        case .known(let known): known.notes
        case .prompted(let one): ["编号 p\(one.id)"] + (one.mine ? ["原来那样是用户自己改的"] : [])
        default: []
        }
    }
}
