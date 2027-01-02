import Foundation
import Shared

// AI 模型名单（第 1 段第 22 张工单，Shared 的 AIModelAPI）：加、改、删、复制一份，每个功能用哪个，试一下通不通；
// 也是统一的问 AI 入口（本机 AI 工具第 02 张，AIAsker）：翻译、整理视频文字这些向它要某个功能分到的那一个（asker），问它一句。
// 名单和分配记在资料库（Library+AIModels），密钥在钥匙串（AISecrets）；网上模型以外的问法（本机 AI 工具）按编号从 localTools 认；
// 同一个编号先看网上模型名单，名单里没有才问本机工具（分配、读名单、测试、取用都照这个先后）。
// 回名单时带上找到的本机 AI 工具、在不在找（LocalToolSearch，第 03 张；没给的——检查、检查版——不找，本机那一栏是空的）；
// 分给了本机 AI 工具、上回没找到它的，补一行「找不到了」（第 04 张）。分给本机 AI 工具时一起选用它的哪个模型（第 07 张；2026-12-04 用户定
// 模型跟着功能走，翻译用 haiku、整理用 opus 各选各的），记在资料库的 toolModels，问的时候交给那个工具。
// 用订阅账号登录的（ChatGPT，第 05 张，docs/adr/0017）按编号从 accounts 认：不是本机 AI 工具，找不到了那一行不补它；分配、测试、取用和本机工具一样。
// 决策模型（快速决策和技能第 10 张）和接口模型记在同一份名单里，多记一样「照哪家的写法问」（format）；只能分给快速决策，测试时问两道是非题（DecisionClient）。
// 快速决策会自己把新收藏的文字发出去，所以选给它以前要用户同意发给这一家：没同意过的回 409，同意过的记住、换回来不再问；内容不出这台电脑的不用同意。
// 每日检查也会自己把内容发出去，一样要同意，另外记（助手第 09 张）。
// 画图的模型（GitHub这条线第 09 张）也在这份名单里，多记一样 image；试的时候真画一张（AIModelBook+Drawing）。
// 向量模型（待定第 303 张）多记一样 embedding，只给语义搜索用，选它、换成本机那个都在 AIModelBook+Vectors。四种模型问法不一样，加好以后不能互相变。
// 识别图片文字（图片文字第 01 张）不找模型也行，怎么选在 AIModelBook+Pictures。
// 写错了回 Rejection（400），原话说清哪里不对；钥匙串存不进去回 500，原话里带钥匙串说的。
actor AIModelBook {
    let library: Library
    let secrets: any AISecrets
    let client: AIClient
    private let localTools: LocalAskers
    private let localSearch: LocalToolSearch?
    private let accounts: LocalAskers

    init(library: Library, secrets: any AISecrets, client: AIClient, localTools: @escaping LocalAskers = { _, _ in nil },
         localSearch: LocalToolSearch? = nil, accounts: @escaping LocalAskers = { _, _ in nil }) {
        self.library = library
        self.secrets = secrets
        self.client = client
        self.localTools = localTools
        self.localSearch = localSearch
        self.accounts = accounts
    }

    /// 本机 AI 工具或订阅账号里认得这个编号的那一个
    private nonisolated func other(_ id: String, _ choice: AIChoice = .init()) -> (any AIAsker)? { accounts(id, choice) ?? localTools(id, choice) }

    typealias Stored = Library.StoredAIModel

    func list() async throws -> AIModelAPI.Models {
        try await present(try await library.storedAIModels())
    }

    /// 叫后台找一遍本机 AI 工具（正在找就不再起一回），先回名单：本机那一栏是上次找到的，searching 是 true。
    /// 打开设置「模型」时快找；点「重新找」时 deep，找得更深。读名单（list）不起
    func findLocal(deep: Bool) async throws -> AIModelAPI.Models {
        await localSearch?.start(deep: deep)
        return try await list()
    }

    /// 加一个，排在最后
    func add(_ draft: AIModelAPI.Draft) async throws -> AIModelAPI.Models {
        let fields = try Self.cleaned(draft)
        let copied = try draft.key == nil ? draft.keyFrom.flatMap { from in try keychain { try secrets.key(for: from) } } : nil
        let stored = try await library.updateAIModels { stored in
            let taken = Set(stored.models.map(\.id))
            var id = Self.newID()
            while taken.contains(id) { id = Self.newID() }
            // 加的第一个图片生成模型：只有「重做封面」用得上它，直接分给它
            let cover = AIModelAPI.Feature.projectCover.rawValue
            if draft.image != nil, stored.uses[cover] == nil, !stored.models.contains(where: { $0.image != nil }) { stored.uses[cover] = id }
            stored.models.append(Stored(id: id, name: fields.name, url: fields.url, model: fields.model, format: draft.format, image: draft.image,
                                        embedding: draft.embedding == true ? true : nil))
        }
        guard let id = stored.models.last?.id else { return try await present(stored) }
        if let key = fields.key ?? copied, !key.isEmpty { try keychain { try secrets.setKey(key, for: id) } }
        return try await present(stored)
    }

    func edit(_ draft: AIModelAPI.Draft) async throws -> AIModelAPI.Models {
        guard let id = draft.id else { throw Rejection.badRequest("id 要模型的编号") }
        let fields = try Self.cleaned(draft)
        let stored = try await library.updateAIModels { stored in
            guard let at = stored.models.firstIndex(where: { $0.id == id }) else { throw Self.gone }
            guard (stored.models[at].format == nil) == (draft.format == nil), (stored.models[at].image == nil) == (draft.image == nil),
                  (stored.models[at].embedding == true) == (draft.embedding == true) else {
                throw Rejection.badRequest("不同种类的模型不能互相改，请另外添加一个")
            }
            let had = stored.models[at]
            stored.models[at] = Stored(id: id, name: fields.name, url: fields.url, model: fields.model, format: draft.format, image: draft.image,
                                       embedding: had.embedding)
            // 语义搜索用着的那个换了地址、模型名：要重新量、重新同意，网页接着再选一回
            let seek = AIModelAPI.Feature.semanticSearch.rawValue
            if stored.uses[seek] == id, (had.url, had.model) != (fields.url, fields.model) { stored.uses[seek] = AIModelAPI.unused }
            // 改成了另一家、还没同意发给它：快速决策先空出来，网页接着问一句再选上
            let decide = AIModelAPI.Feature.quickDecide.rawValue
            if stored.uses[decide] == id, stored.needsAgreement(for: id, in: stored.agreed) { stored.uses[decide] = nil }
            let check = AIModelAPI.Feature.dailyCheck.rawValue
            if stored.uses[check] == id, stored.needsAgreement(for: id, in: stored.agreedChecks) { stored.uses[check] = nil }
            let pictures = AIModelAPI.Feature.readPictures.rawValue
            if stored.uses[pictures] == id, stored.needsAgreement(for: id, in: stored.agreedPictures) { stored.uses[pictures] = nil }
        }
        if let key = fields.key {
            try keychain { key.isEmpty ? try secrets.removeKey(for: id) : try secrets.setKey(key, for: id) }
        }
        if draft.embedding == true { library.vectorBell.ring() }  // 改了密钥：停住的马上再试
        await library.filingModelChanged()
        return try await present(stored)
    }

    /// 选的模型名：两头的空格去掉，空的是默认。会照原样交给工具当参数，所以不许以「-」开头（会被当成别的开关）、不许有空格
    static func localModel(_ text: String) throws(Rejection) -> String? {
        let model = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty else { return nil }
        guard model.count <= AIModelAPI.maxField, !model.hasPrefix("-"), !model.contains(where: \.isWhitespace) else {
            throw .badRequest("模型名不能以「-」开头，也不能有空格、换行")
        }
        return model
    }

    /// 删掉；分给它的功能空出来，钥匙串里它的密钥一起删
    func remove(_ id: String) async throws -> AIModelAPI.Models {
        let stored = try await library.updateAIModels { stored in
            guard stored.models.contains(where: { $0.id == id }) else { throw Self.gone }
            stored.models.removeAll { $0.id == id }
            let seek = AIModelAPI.Feature.semanticSearch.rawValue, sought = stored.uses[seek] == id
            stored.uses = stored.uses.filter { $0.value != id }
            if sought { stored.uses[seek] = AIModelAPI.unused }
            stored.toolModels = stored.toolModels.filter { stored.uses[$0.key] != nil }
            stored.efforts = stored.efforts.filter { stored.uses[$0.key] != nil }
        }
        try keychain { try secrets.removeKey(for: id) }
        await library.filingModelChanged()
        return try await present(stored)
    }

    /// 分给本机 AI 工具时 toolModel 一起记（写空是用它自己的默认）。工具里的模型名单里没有的也照记——名单可能不全，
    /// 工具真没有这个模型时问的那一刻它自己会说，那时报「没有所选模型」（别的软件踩过：名单读不全就当成模型没了、替用户换掉）
    func use(_ use: AIModelAPI.Use, localVectors: @Sendable () async throws -> Void = { throw noLocalVectors }) async throws -> AIModelAPI.Models {
        guard let feature = AIModelAPI.Feature(rawValue: use.feature) else { throw Rejection.badRequest("不认识的功能：\(use.feature)") }
        if feature == .semanticSearch { return try await useVectors(use, local: localVectors) }
        if feature == .readPictures { return try await usePictures(use) }
        let toolModel = try Self.localModel(use.toolModel ?? "")
        let stored = try await library.updateAIModels { stored in
            guard let model = use.model else {
                stored.uses[use.feature] = nil
                stored.toolModels[use.feature] = nil
                stored.efforts[use.feature] = nil
                return
            }
            let online = stored.models.first(where: { $0.id == model })
            guard online != nil || other(model) != nil else { throw Self.gone }
            if use.effort != nil, let why = Self.noEffort(online, model) { throw Rejection.badRequest(why) }
            let draws = use.feature == AIModelAPI.Feature.projectCover.rawValue
            guard online?.embedding != true else { throw Rejection.badRequest("向量模型只能用于语义搜索") }
            guard (online?.image != nil) == draws else { throw Rejection.badRequest(draws ? "重做封面只能使用图片生成模型" : "图片生成模型不能用于这项功能") }
            if use.feature == AIModelAPI.Feature.quickDecide.rawValue {
                if use.agree, let recipient = stored.recipient(model), !stored.agreed.contains(recipient) { stored.agreed.append(recipient) }
                // 选的时候弹的那句里写着收藏原因（第 14 张）、图片中的文字（图片文字第 01 张），一起同意了
                if use.agree {
                    stored.agreeReasons(to: model)
                    stored.agreePictureWords(to: model)
                }
                guard !stored.needsAgreement(for: model, in: stored.agreed) else {
                    throw Rejection(status: 409, message: "自动归类和挑拆解方向会把收藏的文字发给它，需要你先同意")
                }
            } else if online?.format != nil {
                throw Rejection.badRequest("决策模型只能用于自动归类")
            }
            if use.feature == AIModelAPI.Feature.dailyCheck.rawValue {
                if use.agree, let recipient = stored.recipient(model), !stored.agreedChecks.contains(recipient) { stored.agreedChecks.append(recipient) }
                guard !stored.needsAgreement(for: model, in: stored.agreedChecks) else {
                    throw Rejection(status: 409, message: "每日检查会把新存的收藏、新整理的提示词和知识库里新写的句子发给它，需要你先同意")
                }
            }
            stored.uses[use.feature] = model
            stored.toolModels[use.feature] = online == nil ? toolModel : nil
            stored.efforts[use.feature] = use.effort?.rawValue
        }
        if use.feature == AIModelAPI.Feature.quickDecide.rawValue { await library.filingModelChanged() }
        return try await present(stored)
    }

    /// 哪些不能另选思考深度：决策模型、画图的模型没有这一项；Antigravity 的深浅写在模型名里（gemini-4-neon-high），选模型就是选深浅
    static func noEffort(_ online: Stored?, _ id: String) -> String? {
        if let online { return online.talks ? nil : "这个模型不能选择思考深度" }
        guard let spec = LocalToolCatalog.all.first(where: { $0.id == id }), spec.route == .acp else { return nil }
        return "\(spec.name) 的思考深度包含在模型名中，请直接选择对应的模型"
    }

    /// 照填的问一句（经问 AI 的入口，和翻译一样问）；编号不在网上模型名单里、是本机 AI 工具的就问它。
    /// 填得不对（地址不像地址、没写模型名）也回 Tested，和连不上一样在原处说原因
    func test(_ trial: AIModelAPI.Trial) async throws -> AIModelAPI.Tested {
        let asker: any AIAsker
        // 本机 AI 工具的「测试」只看接没接通、能不能用：用它自己的默认模型问
        if let id = trial.id, try await !library.storedAIModels().models.contains(where: { $0.id == id }), let local = other(id) {
            asker = local
        } else {
            let filled: Filled
            switch try self.filled(trial) {
            case .failure(let problem): return AIModelAPI.Tested(ok: false, seconds: 0, message: problem.message)
            case .success(let read): filled = read
            }
            if trial.embedding == true { return await tryVectors(filled) }
            if let format = trial.format {
                return await DecisionClient(client: client.paced(.test)).tryOut(.init(format: format, url: filled.url, model: filled.model, key: filled.key))
            }
            asker = OnlineAsker(client: client.paced(.test), name: filled.model, url: filled.url, model: filled.model, key: filled.key)
        }
        let start = ContinuousClock.now
        let result = await asker.ask([.init(role: "user", content: Self.testQuestion)])
        let seconds = AIClient.seconds(since: start)
        switch result {
        case .success: return AIModelAPI.Tested(ok: true, seconds: seconds, message: "")
        case .failure(let failure): return AIModelAPI.Tested(ok: false, seconds: seconds, message: failure.message)
        }
    }

    struct Filled: Sendable {
        var url: String
        var model: String
        var key: String?
    }

    /// 照填的读出来：没写密钥的用存着的那把；填得不对（地址不像地址、没写模型名）是原因
    func filled(_ trial: AIModelAPI.Trial) throws -> Result<Filled, AIClient.Failure> {
        let url = trial.url.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = trial.model.trimmingCharacters(in: .whitespacesAndNewlines)
        if let problem = Self.unfilled(url) { return .failure(.init(message: problem)) }
        if AIClient.endpoint(url) == nil { return .failure(.init(message: Self.badURL)) }
        if model.isEmpty { return .failure(.init(message: Self.noModel)) }
        let typed = trial.key?.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = try typed.flatMap { $0.isEmpty ? nil : $0 } ?? trial.id.flatMap { id in try keychain { try secrets.key(for: id) } }
        return .success(Filled(url: url, model: model, key: key))
    }

    /// 问 AI 的入口：这个功能分到的那一个（没分配、分的那个删了、不认得了回 nil）。网上模型照名单里填的问，名单里没有的照 localTools 认，
    /// 带上这个功能选的、用它的哪个模型
    func asker(for feature: AIModelAPI.Feature) async throws -> (any AIAsker)? {
        let stored = try await library.storedAIModels()
        guard let id = stored.uses[feature.rawValue] else { return nil }
        return try asker(id, .init(model: stored.toolModels[feature.rawValue], effort: stored.effort(for: feature)), in: stored)
    }

    /// 照编号要那一个的问法
    func asker(_ id: String, _ choice: AIChoice, in stored: Library.StoredAIModels) throws -> (any AIAsker)? {
        guard let model = stored.models.first(where: { $0.id == id }) else { return other(id, choice) }
        // 决策模型、画图的模型、向量模型不会回一段话，用不了这个入口
        guard model.talks else { return nil }
        return OnlineAsker(client: client, name: model.name, url: model.url, model: model.model, key: try keychain { try secrets.key(for: id) },
                           effort: choice.effort)
    }

    /// 问快速决策的入口（快速决策和技能第 12 张）：没选、选的那个删了、不认得了回 nil，那就一条都不问。
    /// 选上时已经同意过发给它（use 那里拦着）；同意以后地址改成了另一家的，改的时候就空出来了（edit）
    func decider() async throws -> (any DecisionAsker)? {
        let stored = try await library.storedAIModels()
        guard let id = stored.uses[AIModelAPI.Feature.quickDecide.rawValue] else { return nil }
        guard let model = stored.models.first(where: { $0.id == id }), let format = model.format else {
            return try await asker(for: .quickDecide).map { WrittenDecision(asker: $0) }
        }
        let key = try keychain { try secrets.key(for: id) }
        return OnlineDecision(label: model.name, client: DecisionClient(client: client),
                              target: .init(format: format, url: model.url, model: model.model, key: key))
    }

    // MARK: - 小零件

    static let gone = Rejection(status: 404, message: "此模型不存在，可能已被删除")
    static let badURL = "接口地址应以 http:// 或 https:// 开头，例如 https://openrouter.ai/api/v1"
    private static let noModel = "请填写模型名，例如 google/gemini-2.5-flash-lite"
    /// 分给了的本机 AI 工具上回没找到时，名单里那一行的说明
    static let missingNote = "找不到了，可能已卸载或移动"

    /// 「开始使用」里 AI 那一项：加了网上模型，或者有功能分给了认得的本机 AI 工具（卸掉了分配还在的也算：清单问的是设没设，不是现在能不能用，
    /// 和网上模型密钥填错了照样算设了一样）
    func configured() async throws -> Bool {
        let stored = try await library.storedAIModels()
        return stored.models.contains(where: \.talks) || stored.uses.values.contains { other($0) != nil }
    }
    /// 设置里点「测试」问的那一句
    static let testQuestion = "这是 himind 在试能不能连上，回一个字：好"

    func present(_ stored: Library.StoredAIModels) async throws -> AIModelAPI.Models {
        let models = try stored.models.map { model in
            AIModelAPI.Model(id: model.id, name: model.name, url: model.url, model: model.model,
                             hasKey: try keychain { try secrets.hasKey(for: model.id) }, format: model.format, image: model.image,
                             embedding: model.embedding)
        }
        let known = Set(stored.models.map(\.id))
        var uses = stored.uses.filter { known.contains($0.value) || other($0.value) != nil }
        // 没选过的，本机那个开着就是它
        let seek = AIModelAPI.Feature.semanticSearch.rawValue
        if stored.uses[seek] == nil, try await library.storedModel(.semantic).on { uses[seek] = AIModelAPI.localVectors }
        // 识别图片文字：没选过的就是 Mac 自带的
        let read = AIModelAPI.Feature.readPictures.rawValue, reads = stored.uses[read] ?? AIModelAPI.macPictures
        if Self.ownPictures.contains(reads) { uses[read] = reads }
        // 选的模型只给分给本机 AI 工具的功能写
        let toolModels = stored.toolModels.filter { feature, _ in uses[feature].map { !known.contains($0) } ?? false }
        let efforts = stored.efforts.filter { uses[$0.key] != nil }.compactMapValues(AIModelAPI.Effort.init(rawValue:))
        var result = AIModelAPI.Models(models: models, uses: uses, toolModels: toolModels, efforts: efforts)
        guard let localSearch else { return try await withAgreements(result, stored) }
        (result.local, result.searching, result.looked) = try await localSearch.current()
        // 分给了本机 AI 工具、上回没找到它（卸掉了、挪走了）：分配照样留着，名单里补一行「找不到了」（规格「名单、分配和接口」），
        // 网页照这一行认得这个编号是本机工具。不找的（检查、检查版）不补：没找过不能说找不到
        for id in Set(result.uses.values).sorted() where !known.contains(id) && !result.local.contains(where: { $0.id == id }) {
            guard let asker = localTools(id, .init()) else { continue }
            result.local.append(.init(id: id, name: asker.name, state: .missing, note: Self.missingNote, version: nil, path: ""))
        }
        return try await withAgreements(result, stored)
    }

    /// 补上选给快速决策以前还要问用户一句的有哪几个（名单里的、找到的本机 AI 工具、ChatGPT 订阅）
    private func withAgreements(_ models: AIModelAPI.Models, _ stored: Library.StoredAIModels) async throws -> AIModelAPI.Models {
        var models = models
        let account = accounts(ChatGPTAPI.id, .init()) == nil ? [] : [ChatGPTAPI.id]
        let asked = models.models.filter { $0.image == nil && $0.embedding != true }.map(\.id) + models.local.map(\.id) + account
        models.toAgree = asked.filter { stored.needsAgreement(for: $0, in: stored.agreed) }
        models.toAgreeChecks = asked.filter { stored.needsAgreement(for: $0, in: stored.agreedChecks) }
        models.toAgreePictures = (stored.models.filter(\.talks).map(\.id) + models.local.map(\.id) + account)
            .filter { stored.needsAgreement(for: $0, in: stored.agreedPictures) }
        models.toAgreeWords = stored.wordsToAgree
        models.toAgreeVectors = stored.models.filter { $0.embedding == true && stored.needsAgreement(for: $0.id, in: stored.agreedVectors) }.map(\.id)
        if !models.toAgreeVectors.isEmpty { models.letters = try await library.vectorLetters() }
        return models
    }

    /// 钥匙串出错换成给人看的话
    func keychain<T>(_ work: () throws -> T) throws -> T {
        do { return try work() } catch {
            AgentLog.write("钥匙串出错：\(error)")
            throw Rejection(status: 500, message: "无法访问钥匙串：\(error)")
        }
    }

    private static func newID() -> String {
        "m" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8).lowercased()
    }

    struct Fields: Sendable {
        var name: String
        var url: String
        var model: String
        /// nil：不动；空：删掉
        var key: String?
    }

    /// 阿里云百炼这类地址里有一段要换成用户自己的（{WorkspaceId}），还没换就说清楚；都换好了回 nil
    private static func unfilled(_ url: String) -> String? {
        guard let open = url.firstIndex(of: "{"), let close = url[open...].firstIndex(of: "}") else { return nil }
        return "请将接口地址中的 \(url[open...close]) 换成你自己的"
    }

    /// 两头的空格、换行去掉；名称空着用模型名
    static func cleaned(_ draft: AIModelAPI.Draft) throws(Rejection) -> Fields {
        let trim = { (text: String) in text.trimmingCharacters(in: .whitespacesAndNewlines) }
        let url = trim(draft.url), model = trim(draft.model), key = draft.key.map(trim)
        guard !url.isEmpty else { throw .badRequest("请填写接口地址，例如 https://openrouter.ai/api/v1") }
        if let problem = unfilled(url) { throw .badRequest(problem) }
        guard url.count <= AIModelAPI.maxField, !url.contains(where: \.isNewline), AIClient.endpoint(url) != nil else { throw .badRequest(badURL) }
        guard !model.isEmpty else { throw .badRequest(noModel) }
        guard model.count <= AIModelAPI.maxField, !model.contains(where: \.isNewline) else { throw .badRequest("模型名不能包含换行") }
        let typed = trim(draft.name)
        guard typed.count <= AIModelAPI.maxName else { throw .badRequest("名称最多 \(AIModelAPI.maxName) 个字") }
        guard [draft.format != nil, draft.image != nil, draft.embedding == true].filter({ $0 }).count < 2 else {
            throw .badRequest("format、image、embedding 只能写一个")
        }
        if let price = draft.image?.price, !(0...AIModelAPI.maxPrice).contains(price) {
            throw .badRequest("每张的价格应在 0 到 \(Int(AIModelAPI.maxPrice)) 元之间")
        }
        if let parallel = draft.image?.parallel, !(1...AIModelAPI.Drawing.maxParallel).contains(parallel) {
            throw .badRequest("同时生成的数量应在 1 到 \(AIModelAPI.Drawing.maxParallel) 之间")
        }
        let name = typed.isEmpty ? String(model.prefix(AIModelAPI.maxName)) : typed
        if let key {
            guard key.count <= AIModelAPI.maxField, !key.contains(where: \.isNewline) else { throw .badRequest("密钥不能包含换行") }
        }
        return Fields(name: name, url: url, model: model, key: key)
    }
}
