import Foundation
import Shared

// 本地模型的接口（Shared 的 LocalModelAPI，搜索第 04 张）：设置「模型」「AI 功能」里经外框转过来，外框是本机程序、不带 Origin，带 Origin 的一律不收。
// 现在什么样回 State（语义搜索、本地语音识别、识别图片文字各一行，连本地处理队列，搜索第 06 张）；对一个模型做一件事的正文 {"key": "semantic|asr|pictures", "action": "download|pause|resume|on|off|delete"}，
// 这时候做不了的（比如正在下时删掉）回 409；改本地处理队列的正文是 QueueChange；一条收藏「现在处理」的正文 {"ids": [1]}，没打开语义搜索回 409。
struct LocalModelRoutes: Sendable {
    let semantic: SemanticSetup
    /// 本地语音识别（视频转文字第 03 张）
    let speech: SpeechSetup
    /// 识别图片文字（图片文字第 01 张）
    let pictures: PicturesSetup
    let queue: LocalQueue
    /// 删掉模型腾出了地方：设置「资料库」的「已用空间」下回要时重数（第 1 段第 46 张）
    let storage: StorageMeter

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", LocalModelAPI.state): return .encoded(try await state())
            case ("POST", LocalModelAPI.model):
                guard let asked = try? JSONDecoder().decode(LocalModelAPI.Request.self, from: request.body) else {
                    throw Rejection.badRequest("正文要写 {\"key\": \"semantic|asr|pictures\", \"action\": \"download|pause|resume|on|off|delete\"}")
                }
                switch asked.key {
                case .semantic: try await semantic.act(asked.action)
                case .asr: try await speech.act(asked.action)
                case .pictures: try await pictures.act(asked.action)
                }
                if asked.action == .delete { await storage.invalidate() }
                // 打开了：马上补队伍（不等下一分钟）
                await queue.tick()
                return .encoded(try await state())
            case ("POST", LocalModelAPI.queue):
                guard let change = try? JSONDecoder().decode(LocalModelAPI.QueueChange.self, from: request.body) else {
                    throw Rejection.badRequest("正文要写 {\"running\": true} 或 {\"mode\": \"night|now|idle\", \"from\": \"23:00\", \"to\": \"08:00\", \"plug\": true, \"slow\": false} 里的几样")
                }
                _ = try await queue.change(change)
                var changed = try await state()
                // 点了「现在开始」：现在开始要等内存的，回话里写在等谁（网页弹提示条）
                if change.running == true, changed.queue?.waitingFor == nil { changed.queue?.waitingFor = await semantic.wouldWait() }
                return .encoded(changed)
            case ("POST", LocalModelAPI.process):
                guard let asked = try? JSONDecoder().decode(LocalModelAPI.ProcessRequest.self, from: request.body), !asked.ids.isEmpty else {
                    throw Rejection.badRequest("正文要写 {\"ids\": [收藏的编号]}")
                }
                let queued = try await queue.processNow(asked.ids)
                return .encoded(LocalModelAPI.Processed(queued: queued, waitingFor: await semantic.wouldWait()))
            case (_, let path) where LocalModelAPI.paths.contains(path):
                return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("处理本地模型时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    private func state() async throws -> LocalModelAPI.State {
        var state = LocalModelAPI.State(models: [try await semantic.model(), try await speech.model(), try await pictures.model()])
        state.queue = try await queue.state()
        if await semantic.usable() { state.meaning = .init(online: await semantic.source().online?.name) }
        return state
    }
}
