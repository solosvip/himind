import Foundation
import Shared

/// 后台管理状态仅供原生程序；不加入 WindowAPI.paths，网页桥无法转发。
/// 检查版写了 --stall-switch 时多一条 POST AgentStatus.stallPath?seconds=N：让资料库卡住 N 秒，看后台、窗口发不发现得了（待定 33）。
struct StatusRoutes: Sendable {
    let library: Library
    var stallSwitch = false

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 原生程序用", status: 403) }
        if request.path == AgentStatus.stallPath { return await stall(request) }
        guard request.method == "GET" else { return .rejected("这个接口只收 GET", status: 405) }
        do { return .encoded(try await library.status()) } catch {
            AgentLog.write("后台状态读取失败：\(error)")
            return .rejected("暂时无法读取后台状态", status: 500)
        }
    }

    private func stall(_ request: Request) async -> Response {
        guard stallSwitch else { return .rejected("没有这个接口", status: 404) }
        guard request.method == "POST" else { return .rejected("这个接口只收 POST", status: 405) }
        guard let text = request.query["seconds"], let seconds = Double(text), (0...600).contains(seconds) else {
            return .rejected("要写卡住几秒：?seconds=0～600", status: 400)
        }
        // 等资料库真的卡上了再回话：不然机器忙时卡住的那件事还没排上，紧跟着来的读写先办完了，检查以为没卡（2026-12-01 后台检查同时跑以后遇到）
        await withCheckedContinuation { (begun: CheckedContinuation<Void, Never>) in
            Task.detached { await library.freeze(seconds: seconds) { begun.resume() } }
        }
        return .encoded(["stalled": seconds])
    }
}
