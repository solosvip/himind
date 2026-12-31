import Foundation
import Shared

// 备份、手机收集、导入。
extension Deeds {
    private static let place = Deed.Need.listed("place", "哪个备份位置", .init(road: .get(BackupAPI.state), list: "destinations")).named("id")
    private static let schedule = ["mode", "hours", "hour", "only_on_power"]
    private static let tidying: [Deed.Choice] = [.init("仅在备份", "only"), .init("本机异常", "broken")]

    static let backup = Group(name: "备份", deeds: [
        .look("看备份", "备份到哪几个位置、上次什么时候、成没成、下次什么时候、哪里不一样", BackupAPI.state),
        Deed(name: "立即备份", about: "现在就备份一次", road: .post(BackupAPI.run)),
        Deed(name: "改自动备份", about: "什么时候自动备份；没说到的不动", road: .post(BackupAPI.schedule),
             needs: [Deed.Need.one("mode", "什么时候", [.init("每隔几小时", "hours"), .init("每天", "daily"), .init("电脑空闲时", "idle"), .init("只手动", "manual")]).maybe,
                     .number("hours", 1...12, "每隔几小时，1、2、3、6、12 里的一个").maybe, .number("hour", 0...23, "每天几点").maybe,
                     .flag("only_on_power", "只在插电时", on: "只在插电时", off: "用电池也备份").maybe],
             also: [.get(BackupAPI.state)],
             calls: { filled, door in [try await timing(filled.values, door)] }, back: { _, door in [try await timing([:], door)] }),
        .look("备份的历史", "一个备份位置里有哪几份、各是什么时候的", .post(BackupAPI.history), [place], only: ["time", "files", "bytes"]),
        Deed(name: "恢复演练", about: "从一个备份位置抽一部分取回来，看看是不是真能恢复", road: .post(BackupAPI.drill), needs: [place]),
        Deed(name: "移除备份位置", about: "以后不往那里备份了，那里已有的文件不删", road: .post(BackupAPI.remove), needs: [place], weight: .ask("要再往那里备份得重新添加")),
        .look("整理备份看几条", "备份和本机不一样的有哪些、各是什么情况", TidyAPI.list, [.one("kind", "看哪一类", tidying)],
              only: ["source", "images", "videos", "bytes", "at", "lost", "choice", "due"]),
        Deed(name: "整理备份", about: "一类里还没定的，都定成恢复到本机、只留在备份，或者从备份删除", road: .post(TidyAPI.decide),
             needs: [.one("kind", "哪一类", tidying), .one("choice", "怎么定", [.init("恢复到本机", "restore"), .init("只留在备份", "keep"), .init("从备份删除", "delete")])],
             also: [.get(TidyAPI.list)], weight: .ask("整类一起定，定成删除的过了期限就从备份里删掉"),
             calls: { filled, door in
                 let rows = try await door.get(TidyAPI.list, ["kind": filled.text("kind") ?? ""])["items"].array ?? []
                 let left = rows.filter { $0["choice"] == .null }.map { row in
                     JSONValue.object(["kind": filled["kind"], "folder": row["folder"], "choice": filled["choice"]])
                 }
                 guard !left.isEmpty else { throw Rejection.badRequest("这一类里没有还没定的") }
                 return stride(from: 0, to: left.count, by: TidyAPI.maxDecisions).map { from in
                     .init(.post(TidyAPI.decide), ["decisions": .array(Array(left[from..<min(from + TidyAPI.maxDecisions, left.count)]))])
                 }
             }),
        Deed(name: "立即从备份删除", about: "定成从备份删除的，不等期限，现在就删", road: .post(TidyAPI.erase), also: [.get(TidyAPI.list)], weight: .ask("从备份里删掉就找不回来了"),
             calls: { _, door in
                 let rows = try await door.get(TidyAPI.list, ["kind": "only"])["items"].array ?? [],
                     going = rows.filter { $0["choice"].string == "delete" }.map { $0["folder"] }
                 guard !going.isEmpty else { throw Rejection.badRequest("没有定成从备份删除的") }
                 return stride(from: 0, to: going.count, by: TidyAPI.maxDecisions).map { from in
                     .init(.post(TidyAPI.erase), ["folders": .array(Array(going[from..<min(from + TidyAPI.maxDecisions, going.count)]))])
                 }
             }),
        .look("另一台 Mac 多存的", "另一台 Mac 备份在同一个地方时，它比这台多存了几条", BackupAPI.macsExtra, only: ["source"]),
        Deed(name: "另一台 Mac 怎么办", about: "另一台已经不用了，还是两台都在用；不用了的可以把它多存的并过来", road: .post(BackupAPI.macs),
             needs: [.one("choice", "怎么办", [.init("已不用", "retired"), .init("两台都在用", "separate")]),
                 .flag("merge", "把它多存的并过来写 true", on: "多存的并过来", off: "").maybe],
             weight: .ask("定了以后，备份照这个来清理旧的")),
        .look("还原情况", "从备份还原到哪了", RestoreAPI.state),
        Deed(name: "暂停还原", about: "从备份还原先停下，或者接着", road: .post(RestoreAPI.pause), needs: [.flag("paused", "暂停写 true，接着写 false", on: "", off: "接着")]),
    ])

    /// 那条路要四样一起交：没说到的照现在的写
    private static func timing(_ new: [String: JSONValue], _ door: DeedDoor) async throws -> DeedCall {
        let now = try await door.get(BackupAPI.state)["schedule"]
        return .init(.post(BackupAPI.schedule), Dictionary(uniqueKeysWithValues: schedule.map { ($0, new[$0] ?? now[$0]) }))
    }

    private static let link = Deed.Need.text("url", "收件箱里哪条链接，照抄它的 url")

    static let inbox = Group(name: "手机收集和导入", deeds: [
        .look("手机收集情况", "快捷指令收集开没开、收下了几条", PhoneAPI.inbox),
        Deed(name: "手机收集", about: "手机上用快捷指令发来的收不收", road: .put(PhoneAPI.inbox), needs: [.flag("on", "收写 true，不收写 false")], also: [.get(PhoneAPI.inbox)],
             back: { _, door in [.init(.put(PhoneAPI.inbox), ["on": try await door.get(PhoneAPI.inbox)["on"]])] }),
        .look("收件箱", "手机发来、还没存下的链接有哪几条", PhoneAPI.waiting, keeps: ["url"]),
        Deed(name: "移出收件箱", about: "一条链接不要了", road: .post(PhoneAPI.removeWaiting), needs: [link],
            back: { filled, _ in [.init(.post(PhoneAPI.restoreWaiting), ["url": filled["url"]])] }),
        Deed(name: "放回收件箱", about: "刚移出去的一条放回来", road: .post(PhoneAPI.restoreWaiting), needs: [link]),
        Deed(name: "重试收件箱的链接", about: "没收成的一条再试一次", road: .post(PhoneAPI.retryWaiting), needs: [link]),
        .look("Telegram 情况", "Telegram 机器人连上没有、收下了几条", TelegramAPI.bot, keeps: ["user"]),
        Deed(name: "Telegram 换账号", about: "忘掉认的那个账号，等下一个给机器人发话的", road: .post(TelegramAPI.rebind), weight: .ask("现在这个账号发来的就不收了")),
        Deed(name: "断开 Telegram", about: "不再用机器人收，口令删掉", road: .post(TelegramAPI.remove), weight: .ask("口令会一起删掉，要再用得重新贴")),
        .look("导入旧推文情况", "旧推文导到哪了", ImportAPI.state),
        Deed(name: "导入旧推文", about: "从旧的推文数据库导进来；导过的接着上次的地方", road: .post(ImportAPI.start), needs: [.text("path", "旧库文件完整的位置")], weight: .ask("会一下子添进很多条收藏")),
        Deed(name: "暂停导入旧推文", about: "先停下，或者接着导", road: .post(ImportAPI.pause), needs: [.flag("paused", "暂停写 true，接着写 false", on: "", off: "接着导")]),
        .look("导入 HiGitHub 情况", "HiGitHub 的项目导到哪了、说明书还剩几个", HiGitHubAPI.state),
        Deed(name: "导入 HiGitHub", about: "把 HiGitHub 导出的文件导进来", road: .post(HiGitHubAPI.start),
             needs: [.text("path", "导出的文件完整的位置"), .flag("archived", "归档的也导写 true", on: "归档的也导", off: "归档的不导")], weight: .ask("会一下子添进很多个项目")),
        Deed(name: "补 HiGitHub 说明书", about: "导进来的项目补说明书：暂停、接着，没取到的再试", road: .post(HiGitHubAPI.readmes),
             needs: [.one("action", "做什么", [.init("暂停", "pause"), .init("接着", "resume"), .init("再试", "retry")])]),
    ])
}
