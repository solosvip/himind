import Foundation
import Shared

// 翻译的接口（Shared 的 TranslateAPI，第 1 段第 23 张工单）：网页经外框转过来，外框是本机程序、不带 Origin；带 Origin 的一律不收。
// 先问资料库要翻哪几段；都翻过了（或者没有能翻的）直接回详情，不去问模型。
// 要问时向问 AI 的入口要「外文翻译」分到的那一个：还没分配回 428（网页出「去设置」）；模型那边没成回 502，原因说成人话。
// 翻的时候翻好一段记一段，详情当场看得到；没成的，翻好的留着，再点只翻剩下的（Library+TranslationDrafts）。
// 新存的后台自己翻（TranslateAPI.auto，AutoTranslator）：开、关、补翻以前的也走这里。
// 视频的文字稿（TranslateAPI.transcript，待定第 29 张）一样：先问资料库这个视频还要翻哪几段，都翻过了直接回它现在的样子。
struct TranslateRoutes: Sendable {
    let library: Library
    let book: AIModelBook
    let translator: Translator
    let auto: AutoTranslator

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        guard TranslateAPI.paths.contains(request.path) else { return .rejected("没有这个接口：\(request.path)", status: 404) }
        let reads = request.method == "GET" && request.path == TranslateAPI.auto
        guard request.method == "POST" || reads else { return .rejected("\(request.path) 不收 \(request.method)", status: 405) }
        do {
            if reads { return .encoded(try await auto.state()) }
            if request.path == TranslateAPI.auto { return .encoded(try await auto.act(Self.action(request.body))) }
            if request.path == TranslateAPI.transcript { return try await transcript(TranscribeRoutes.video(request.body)) }
            let asked = try Self.request(request.body)
            let pieces = try await library.translationPieces(asked)
            guard !pieces.isEmpty else { return .encoded(try await library.saveTranslation(asked, [:])) }
            guard let asker = try await book.asker(for: .translate) else {
                return .rejected(TranslateAPI.noModel, status: TranslateAPI.noModelStatus)
            }
            var detail = try await translator.carry(asked, pieces, in: library, with: asker)
            await library.translatedByHand(.item(asked.id))
            detail.auto = try await library.autoTranslation(of: asked.id)
            return .encoded(detail)
        } catch let failure as AIClient.Failure {
            return .rejected(failure.message, status: 502)
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("翻译时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    private func transcript(_ asked: TranscribeAPI.Request) async throws -> Response {
        let pieces = try await library.transcriptTranslationPieces(asked)
        let asker = try await book.asker(for: .translate)
        guard !pieces.isEmpty else { return .encoded(try await library.saveTranscriptTranslation(asked, [:], by: asker?.name)) }
        guard let asker else { return .rejected(TranslateAPI.noModel, status: TranslateAPI.noModelStatus) }
        let video = try await library.transcriptVideo(asked)
        switch await translator.translate(pieces, of: asked.id, part: video, in: library, with: asker) {
        case .failure(let failure):
            await library.leaveTranscriptTranslation(item: asked.id, video: video)
            return .rejected(failure.message, status: 502)
        case .success(let texts): return .encoded(try await library.saveTranscriptTranslation(asked, texts, by: asker.name))
        }
    }

    private static func action(_ body: Data) throws(Rejection) -> TranslateAPI.Act.Action {
        guard let action = try RequestBody.fields(body, known: ["action"])["action"]?.string.flatMap(TranslateAPI.Act.Action.init(rawValue:)) else {
            throw .badRequest("action 要写 on、off、fill、stop、retry 里的一个")
        }
        return action
    }

    /// 正文：id 是收藏的编号，part 是 main 或一条评论的推文编号。多写了别的、类型不对都拒收
    private static func request(_ body: Data) throws(Rejection) -> TranslateAPI.Request {
        let fields = try RequestBody.fields(body, known: ["id", "part"])
        guard let id = fields["id"]?.int, id > 0 else { throw .badRequest("id 要写收藏的编号") }
        guard case .string(let part)? = fields["part"], !part.isEmpty else { throw .badRequest("part 要写 main 或一条评论的推文编号") }
        return TranslateAPI.Request(id: id, part: part)
    }
}
