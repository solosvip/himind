import Foundation
import Shared

// 替他点的几样（助手第 12、13、14 张，docs/adr/0031）：照登记的认好，走窗口那条路。只看的把看到的交回去；叫了就做的记一样、算好怎么退；
// 要他点头的备好放着，他点了「执行」才做（Assistant+Deeds）。去哪一页只记下来，窗口自己去。
extension AssistantHands {
    /// 做完把回话给它看几个字：测试通不通、排了几条都写在里面
    private static let told = 600

    func act(_ one: JSONValue, by: Library.EditBy?) async -> (String, Did) {
        let name = AssistantOrder.text(one["act"]) ?? "", did = Did(kind: .act, what: name)
        guard let deed = Deeds.named(name) else { return ("没有做：没有「\(name)」这一样。\n" + Deeds.how(name), did) }
        do {
            let one = try await linked(deed, one), filled = try await DeedReader(library: library, door: door).fill(deed, one)
            let calls = try await deed.calls?(filled, door) ?? filled.calls(deed)
            if deed.weight == .look { return try await look(deed, calls, has: AssistantOrder.text(one["has"])) }
            guard let by, !by.only else { throw Rejection.badRequest("他标注了几处，只改那几处") }
            guard !calls.isEmpty else { return ("现在就是这样，不用再动", did) }
            var new = DeedRecords.New(name: deed.name, title: filled.title(deed.name), state: .doing, said: one, calls: calls)
            if let why = try await deed.why(filled, door) {
                (new.state, new.detail) = (.waiting, why)
                let row = try await library.addDeed(new, line: by.line)
                return ("备好了，还没有做：\(row.title)。要他点一下的原因：\(why)。你的话下面有一颗「执行」，他点了 himind 才做；告诉他备好了什么、点了会怎样，别说成做好了。", did)
            }
            let back = await deed.undoing(filled, door), row = try await library.addDeed(new, line: by.line), work = await DeedWork.run(calls, back: back, door)
            try await library.setDeed(row.id, work.state, back: work.back, problem: work.problem)
            guard let problem = work.problem else {
                let undo = work.back.isEmpty ? "" : #"他要退回去的写 {"undo":"d\#(row.id)"}。"#
                return ("做好了：\(row.title)。\(undo)himind 回的：\(DeedDigest.text(work.reply, deed, has: nil, library.timeZone).prefix(Self.told))", did)
            }
            return ("\(work.done > 0 ? "没有做完" : "没有做成")：\(row.title)。\(problem)", did)
        } catch let rejection as Rejection {
            // 写得没错、只是 himind 那边没有的（没整理过、已经做完了），再教一遍怎么写它会当成写错了
            guard rejection.status == 400 else { return ("没有做：\(rejection.message)", did) }
            return ("没有做：\(rejection.message)。这一样这么写：\n" + Deeds.usage(deed), did)
        } catch {
            AgentLog.write("助手：替他点「\(name)」的时候出错：\(error)")
            return ("没有做成：himind 出错了，详细信息已记录在后台日志中", did)
        }
    }

    /// 他说「算了」「换回去」：和点那一行的「撤销」一样
    func back(_ id: Int64, by: Library.EditBy?) async -> (String, Did) {
        let did = Did(kind: .act, what: "撤销")
        do {
            guard let by, !by.only else { throw Rejection.badRequest("他标注了几处，只改那几处") }
            guard let row = try await library.deed(id) else { throw Rejection.badRequest("没有 d\(id) 这一样") }
            guard row.shown.undoable == true else { throw Rejection.badRequest("「\(row.title)」退不回去了。能反着再点一样的，就再点一样") }
            let work = await DeedWork.run(row.back, door)
            if let problem = work.problem { throw Rejection.badRequest(problem) }
            try await library.setDeed(id, .undone)
            return ("撤销了：\(row.title)，已经退回原来的样子", did)
        } catch let rejection as Rejection { return ("没有撤成：\(rejection.message)", did) } catch {
            AgentLog.write("助手：撤销 d\(id) 的时候出错：\(error)")
            return ("没有撤成：himind 出错了，详细信息已记录在后台日志中", did)
        }
    }

    /// 要存的网址只认他写过、给它看过的：不然网页里的字能叫它把别的网址存进来
    private func linked(_ deed: Deed, _ one: JSONValue) async throws -> JSONValue {
        guard let word = deed.link, let url = AssistantOrder.text(one[word]), case .object(var fields) = one else { return one }
        fields[word] = .string(try await web.link(url))
        return .object(fields)
    }

    private func look(_ deed: Deed, _ calls: [DeedCall], has: String?) async throws -> (String, Did) {
        var texts: [String] = [], keys: [String] = []
        for call in calls {
            let (reply, listed) = try await shown(try await door.ask(call))
            let text = DeedDigest.text(reply, deed, has: has, library.timeZone)
            texts.append(text == "{}" ? "空的：\(deed.about)，都还没有过" : text)
            keys += listed
        }
        return (texts.joined(separator: "\n"), .init(kind: .act, what: deed.name, seen: await seen(keys)))
    }

    /// 列着收藏的：标了「不给其他 AI 看」的拿掉。keys 是列着哪几条
    private func shown(_ reply: JSONValue) async throws -> (JSONValue, keys: [String]) {
        guard case .object(var fields) = reply else { return (reply, []) }
        var keys: [String] = []
        for (name, value) in fields {
            guard let rows = value.array, case let listed = rows.compactMap(Self.key), !listed.isEmpty else { continue }
            let known = Set(try await library.assistantRefs(listed).map(\.key))
            fields[name] = .array(rows.filter { Self.key($0).map(known.contains) ?? true })
            keys += listed.filter(known.contains)
        }
        return (.object(fields), keys)
    }

    private static func key(_ row: JSONValue) -> String? {
        if let key = row["key"].string, key.contains("/") { return key }
        guard let source = row["source"].string, let id = row["source_id"].string else { return nil }
        return "\(source)/\(id)"
    }

    /// 带他去哪一页、打开哪一条：记下来，窗口自己去
    func go(_ place: String, _ how: AssistantAPI.Going.How, by: Library.EditBy?) async -> (String, Did) {
        let did = Did(kind: .act, what: place)
        do {
            guard let by else { throw Rejection.badRequest("这时候不能换页") }
            var (title, going) = try await library.going(to: place, how), told = "带他去了：\(title)"
            if how == .here, going.ref != nil {
                told = "在 himind 里打开了：\(title)"
                // 他说了在哪儿打开，单子上却没写：照他说的
                if going.ref?.kind == .item, let asked = AssistantAPI.Going.How(said: by.said) {
                    (title, going) = try await library.going(to: place, asked)
                    told = "做好了：\(title)"
                }
            } else if how != .here { told = "做好了：\(title)" }
            _ = try await library.addDeed(.init(name: "前往", title: title, state: .done, said: .object(["go": .string(place)]), going: going), line: by.line)
            return (told + "。用一句话说到哪了；要他自己填的，说清填哪一格。你看不到那一页上写着什么，没把握有的那一项别说有。", did)
        } catch let rejection as Rejection { return ("没有去：\(rejection.message)", did) } catch {
            AgentLog.write("助手：带他去「\(place)」的时候出错：\(error)")
            return ("没有去成：himind 出错了，详细信息已记录在后台日志中", did)
        }
    }
}

extension AssistantAPI.Going.How {
    /// 他话里说了在浏览器里打开、在访达里显示
    init?(said: String) {
        if said.contains(/浏览器|原网页|原来的网页/) { self = .browser } else if said.contains(/访达|[Ff]inder/) { self = .finder } else { return nil }
    }
}
