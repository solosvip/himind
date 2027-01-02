import Foundation

// 知识库在资料库这一头。存取都在 Knowledge/KnowledgeStore；这里管它不知道的事：收藏文件夹里的东西怎么读成给 AI 看的全文，
// 原文动过的原话什么时候对。改完跟开着的窗口说一声挂在 KnowledgeStore.changed 上（Library.init）。
extension Library {
    // MARK: - 给拆解用的

    /// 拼给 AI 的方向说明：词表和「要你填的」换好。body 给了就用它（设置里试跑还没存的说明），direction 只用来填那几格，可以没有
    func knowledgeInstructions(of direction: String?, body: String?) throws -> String {
        let file = try direction.flatMap { try knowledge.directions.file($0) }
        let words = try knowledge.directions.wordLists()
        if var file {
            if let body { file.body = body }
            return file.instructions(words)
        }
        guard let body else { throw Rejection(status: 404, message: "找不到这个拆解方向，可能已被删除") }
        return words.filled(into: body)
    }

    /// 一条收藏给 AI 看的全文：开头几行，空一行，接原文。version 是原文的指纹，交回来时写进 Split.textVersion
    /// studied：评论区里别人说的去掉（knowledgeMaterial）
    func knowledgeText(of key: String, studied: Bool = false) throws -> Knowledge.FullText {
        var material = try knowledgeMaterial(key, studied: studied)
        material.head.usual = try knowledge.usual(source: material.source)
        return .init(key: key, text: material.head.text + "\n\n" + material.text.reading, version: material.text.version)
    }

    /// 一条收藏开头那几行（谁写的、哪天发的、网址）；彻底删了的没有原件，读不出来
    func knowledgeHead(of key: String) throws -> KnowledgeHead { try knowledgeMaterial(key).head }

    /// 拆好了一份：原话核对过的存进知识库
    func storeSplit(_ split: Knowledge.Split) throws -> Knowledge.SplitReply {
        let material = try knowledgeMaterial(split.item)
        return try knowledge.split(split, item: material.item, text: material.text, stats: material.stats, at: now()).reply
    }

    /// 试跑：和 storeSplit 走同一道核对，什么都不写。回留下来的几份和扔掉的；方向不在库里（正在写的新方向）也核对得了
    func checkSplit(_ split: Knowledge.Split) throws -> (entries: [Knowledge.Split.Entry], refused: [Knowledge.SplitReply.Refused]) {
        let material = try knowledgeMaterial(split.item)
        try KnowledgeSplitCheck.validate(split)
        var check = KnowledgeSplitCheck(material.text)
        let entries = split.entries.map { check.entry($0).passed }
        return (entries, check.refused)
    }

    /// 还没写进收藏文件夹的拆解结果接着写：一批一批，两批之间让别的先做。中途退出不丢，下回开库接着写
    func fileMoreSplits() async {
        guard !knowledge.filing.running else {
            knowledge.filing.again = true
            return
        }
        knowledge.filing.running = true
        defer { knowledge.filing.running = false }
        repeat {
            knowledge.filing.again = false
            var after: Int64? = 0
            while let from = after {
                await Task.yield()
                after = knowledge.fileSplits(after: from)
            }
        } while knowledge.filing.again
    }

    // MARK: - 带原话的几页：看到以前先对

    /// 哪几条收藏的原话要对：等着沉淀的、这个条目的、这一条的、这个主题引到的。都照号找（KnowledgeIndexTests 守着）
    static let pendingSources = "JOIN kb_entries e ON e.item = k.id JOIN kb_sayings s ON s.entry = e.id WHERE s.state = 'pending'"
    static let entrySources = "JOIN kb_entries e ON e.item = k.id WHERE e.id = ?"
    static let itemSources = "WHERE k.id = ?"
    static let topicSources = """
        JOIN kb_sources o ON o.item = k.id JOIN kb_places p ON p.claim = o.claim JOIN kb_nodes f ON f.id = p.facet WHERE f.parent = ?
        """

    /// 全部拆解方向（带正文和版本）、词表
    func knowledgeDirections() throws -> Knowledge.Directions {
        var list = try knowledge.directionList()
        if try studySince() != nil { list.studies = true }
        return list
    }

    /// ready 写了现在几点：没归成、先放着的不在里面
    func knowledgePending(limit: Int, ready now: Date? = nil) throws -> [Knowledge.Pending] {
        try catchUpKnowledge(Self.pendingSources, [])
        return try knowledge.pending(limit: limit, ready: now)
    }

    func knowledgeEntry(_ id: String) throws -> Knowledge.Entry {
        try catchUpKnowledge(Self.entrySources, [.text(id)])
        return try knowledge.entry(id)
    }

    func knowledgeTopic(_ asked: String) throws -> Knowledge.Topic {
        try catchUpKnowledge(Self.topicSources, [.text(knowledge.home(asked) ?? asked)])
        return try knowledge.topic(asked)
    }

    /// 一条收藏的原文，长在树上的几句标在字上。彻底删掉的、原始数据读不出来的没有原文，当时的原话还在
    func knowledgeOriginal(source: String, sourceId: String) throws -> Knowledge.Original {
        let found = try knowledge.found(source: source, sourceId: sourceId)
        if let kept = found.kept { try catchUpKnowledge(Self.itemSources, [.integer(kept)]) }
        return try knowledge.original(found.item, kept: found.kept, text: found.item.id.flatMap { try? knowledgeMaterial($0).text })
    }

    /// 别的几页、用户改、沉淀：不用碰收藏文件夹的，直接照 KnowledgeStore 的样子给
    func withKnowledge<Value: Sendable>(_ body: @Sendable (KnowledgeStore) throws -> Value) throws -> Value { try body(knowledge) }

    /// 这几条里原文动过的，原话照现在的全文对一遍。原始数据读不出来的先放着，下回再试
    private func catchUpKnowledge(_ filter: String, _ values: [SQLite.Value]) throws {
        for one in try knowledge.unchecked(filter, values) {
            guard let material = try? knowledgeMaterial(one.item) else { continue }
            try knowledge.database.transaction { try knowledge.recheck(one.kept, material.text) }
        }
    }

    // MARK: - 一条收藏现在的样子

    /// 照原始数据现算的原文。不带译文、视频文字：视频文字按视频一段段接在原文里，译文不算原文（拆解、圈提示词都从这里读）
    struct Original {
        let source: Source
        let folder: URL
        let raw: JSONValue
        let contents: Contents
    }

    func original(_ id: Int64) throws -> Original {
        guard let item = try database.detailItem(id), let source = source(item.source) else { throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除") }
        guard !item.needsCompletion else { throw Rejection(status: 409, message: "这条收藏目前只有链接，还没有内容") }
        let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
        guard let raw = try existingRawData(in: folder) else { throw Rejection(status: 409, message: "这条收藏的原始数据已丢失") }
        return Original(source: source, folder: folder, raw: raw, contents: try source.adapter.contents(raw, saved: item.savedAt, timeZone: timeZone))
    }

    struct KnowledgeMaterial {
        let item: Int64
        let source: String
        var head: KnowledgeHead
        let text: KnowledgeText
        /// 这一刻多少人看过、存了
        let stats: Knowledge.Item.Stats?
    }

    private func knowledgeMaterial(_ key: String, studied: Bool = false) throws -> KnowledgeMaterial {
        let parts = key.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2, let item = try database.item(source: parts[0], sourceId: parts[1]) else {
            throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除")
        }
        return try knowledgeMaterial(item.id, studied: studied)
    }

    /// studied：拿去分析、写进知识库的那一份，评论区里别人说的去掉（AuthorOnly）；指纹、核对原话的字还是整份的
    func knowledgeMaterial(_ id: Int64, studied: Bool = false) throws -> KnowledgeMaterial {
        let kept = try original(id), source = kept.source, contents = kept.contents, folder = kept.folder
        let transcripts = Transcripts.read(in: folder), seen = KnowledgeText.seen(in: folder), own = Self.ownPicture(kept)
        var text = KnowledgeText(contents, videos: Self.videos(source, kept.raw, contents), transcripts: transcripts, seen: seen, own: own)
        if studied, case let raw = source.adapter.authorOnly(kept.raw), raw != kept.raw {
            // 保存时间只写在开头那几行，全文里没有
            let mine = try source.adapter.contents(raw, saved: now(), timeZone: timeZone)
            text.keep(only: KnowledgeText(mine, videos: Self.videos(source, raw, mine), transcripts: transcripts, seen: seen, own: own, numbered: text.media))
        }
        let views = contents.preview?.stats?.views.map(Int.init), saves = source.adapter.saves(in: kept.raw)
        return KnowledgeMaterial(item: id, source: source.id, head: KnowledgeHead(contents, title: text.title, saves: saves), text: text,
                                 stats: views == nil && saves == nil ? nil : .init(views: views, saves: saves))
    }

    /// 能转文字的视频，照 内容.md 里的先后。YouTube、电脑上的文件，视频不算要下载的文件，照适配器列的认（同 Library+Transcribe 的 videoFiles）
    private static func videos(_ source: Source, _ raw: JSONValue, _ contents: Contents) -> [String] {
        source.playsOnline || source.local ? source.adapter.speechVideos(in: raw).map(\.url)
            : contents.files.filter { $0.kind == .video && !$0.live }.map(\.url)
    }

    /// 自己拖进来的一张图；别的是 nil
    private static func ownPicture(_ kept: Original) -> KnowledgeText.Picture? {
        guard kept.source == .image, let record = try? LocalFileRecord(kept.raw) else { return nil }
        return .init(path: record.file, url: record.address)
    }

    /// 自己拖进来的图片，里面没有字、读不开：拿去问 AI 也只有一个文件名。回为什么没有可拆的；别的是 nil
    func wordless(_ id: Int64) throws -> String? {
        let kept = try original(id)
        guard let own = Self.ownPicture(kept) else { return nil }
        guard let words = KnowledgeText.seen(in: kept.folder)[own.url] else { return "图片无法读取" }
        return words.contains { $0.isLetter || $0.isNumber } ? nil : "图里没有字"
    }
}
