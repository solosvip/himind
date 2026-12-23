import Foundation

extension Library {
    /// 关键词搜索要搜的字（ItemSearch）在开库时、整条恢复回来以后（Library.takeBack）补缺：这一版以前存的、照旧挑法算的，照原始数据重算。
    /// 只存了链接、内容还没拿到的先记空的（补全时跟着重新抓取记上）；读不出来的留着，下次开后台再试。
    /// 读不出来的只逐条记前几条（AgentLogBatch），一批文件夹丢了时日志不一回涨几十 MB；log 是写到哪（检查里换成收起来）
    static func backfillSearch(_ database: CoreDatabase, root: URL, timeZone: TimeZone, sources: [Source],
                               log: @escaping (String) -> Void = AgentLog.write) throws {
        var failed = AgentLogBatch(summary: { "还有 \($0) 条收藏要搜的字也没补成，没逐条记，下次开后台再试" }, log: log)
        for item in try database.search.missing() {
            if item.needsCompletion {
                try database.search.backfill(item: item.id, text: "")
                continue
            }
            guard let source = sources.first(where: { $0.id == item.source }) else { continue }
            do {
                let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
                let raw = try JSONValue.parse(Data(contentsOf: folder.appending(path: rawDataFile)))
                let contents = try source.adapter.contents(raw, saved: item.saved, timeZone: timeZone, annotations: Annotations.read(in: folder))
                try database.search.backfill(item: item.id, text: contents.search)
            } catch {
                failed.write("第 \(item.id) 条收藏要搜的字没补成，下次开后台再试：\(error)")
            }
        }
        failed.finish()
    }
}
