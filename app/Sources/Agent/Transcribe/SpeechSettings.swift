import Foundation
import Shared

// 设置「视频转写」（视频转文字第 01 张，Shared 的 TranscribeAPI）：用什么转、网上服务的接口地址和模型名记在资料库（Library+Transcribe），
// 密钥只在钥匙串（KeychainSecrets.transcribe 那一组，账户名是 account），从不回给网页。转文字的那件活（Transcriber）问它现在用哪个引擎。
// 选本机模型（第 03 张）随时存得进：设置「模型」里的本地语音识别下好、开着才算设好（ready），没下好时排着的等它。
// 写错了回 Rejection（400），原话说清哪里不对；钥匙串存不进去回 500。
actor SpeechSettings {
    static let account = "online"

    private let library: Library
    private let secrets: any AISecrets
    private let session: URLSession
    private let again: AskAgain
    private let local: SpeechSetup

    init(library: Library, secrets: any AISecrets, network: URLSessionConfiguration, local: SpeechSetup, pace: AskPace = AskPace()) {
        self.library = library
        self.secrets = secrets
        session = OnlineSpeech.session(network)
        again = AskAgain(pace)
        self.local = local
    }

    func settings() async throws -> TranscribeAPI.Settings {
        let stored = try await library.storedTranscribe()
        let hasKey = (try? secrets.hasKey(for: Self.account)) ?? false
        let ready = stored.engine == .local ? await local.usable() : stored.ready
        return TranscribeAPI.Settings(engine: stored.engine, url: stored.url, model: stored.model, hasKey: hasKey, ready: ready,
                                      missing: ready ? nil : await missing(stored.engine), when: stored.when ?? .manual, tidy: stored.tidy ?? false,
                                      translate: stored.translate ?? false)
    }

    func save(_ draft: TranscribeAPI.Draft) async throws -> TranscribeAPI.Settings {
        let url = draft.url.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = draft.model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard [url, model, draft.key ?? ""].allSatisfy({ $0.count <= TranscribeAPI.maxField }) else { throw Rejection.badRequest("内容过长") }
        guard url.isEmpty || OnlineSpeech.endpoint(url) != nil else { throw Rejection.badRequest(OnlineSpeech.badURL) }
        if let key = draft.key {
            do {
                let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
                if key.isEmpty { try secrets.removeKey(for: Self.account) } else { try secrets.setKey(key, for: Self.account) }
            } catch {
                throw Rejection(status: 500, message: "无法将密钥存入钥匙串：\(error)")
            }
        }
        // 填服务的窗口不带什么时候转、整不整理、翻不翻：照旧
        let before = try await library.storedTranscribe()
        try await library.setStoredTranscribe(Library.StoredTranscribe(engine: draft.engine, url: url, model: model, when: draft.when ?? before.when,
                                                                       tidy: draft.tidy ?? before.tidy, translate: draft.translate ?? before.translate))
        return try await settings()
    }

    func test(_ trial: TranscribeAPI.Trial) async -> TranscribeAPI.Tested {
        let key = trial.key ?? (try? secrets.key(for: Self.account)) ?? nil
        return await OnlineSpeech(url: trial.url, model: trial.model.trimmingCharacters(in: .whitespacesAndNewlines), key: key, session: session,
                                  again: AskAgain(.test)).test()
    }

    /// 现在转不了（engine 是 nil）时怎么说：没选、选了网上的没填好是 noEngine；选了本机模型的说它没下好还是关着
    func missing() async -> String {
        await missing(try? await library.storedTranscribe().engine)
    }

    private func missing(_ engine: TranscribeAPI.Engine?) async -> String {
        guard engine == .local else { return TranscribeAPI.noEngine }
        if let blocked = await local.updateBlocked() { return blocked }  // 补装库没成、暂停着（本地模型统一管理第 02 张）
        return await local.downloaded() ? TranscribeAPI.localOff : TranscribeAPI.noLocal
    }

    /// 现在用哪个引擎转；没设好是 nil（详情里说「先在设置里选用什么转」）；选了本机模型、还没下好或关着也是 nil
    func engine() async throws -> (any SpeechEngine)? {
        let stored = try await library.storedTranscribe()
        guard stored.ready else { return nil }
        if stored.engine == .local { return await local.engine() }
        let key = try? secrets.key(for: Self.account)
        return OnlineSpeech(url: stored.url, model: stored.model, key: key ?? nil, session: session, again: again)
    }

}
