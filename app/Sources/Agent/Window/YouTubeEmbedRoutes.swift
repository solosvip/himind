import Foundation
import Shared

/// 在 himind 窗口里放 YouTube 的本机中转页（YouTube这条线第 05 张，Shared 的 YouTubeEmbed 说了为什么要中转）：GET /v1/youtube/play?v=<视频编号>。
/// 中转页铺满一个框，里面用 YouTube 官方的 IFrame Player API 嵌播放器（2026-12-17 实验/YouTube内嵌播放/ 的中转页.html 放得起来），
/// 和外面的窗口（详情的播放区）用 postMessage 说话，消息都带 himind: "youtube"：
///   中转页 → 窗口：ready（能放了，带总长 duration 秒）、time（放到第几秒 at，放着的时候每 250 毫秒一回，停下、跳过去时也来一回）、
///                  state（YouTube 的播放状态 state：1 在放、2 停了、0 放完……）、error（YouTube 不给放，带它的错号 code：101、150 作者不许、
///                  152、153 没来源……一律算放不了）、offline（YouTube 的播放器程序要不来，多半没联网）；
///   窗口 → 中转页：seek（跳到第 at 秒接着放）。
/// 中转页只是一段固定的网页加视频编号，不读资料库，谁要都给（窗口嵌它时没有 Origin）；编号不对回 404。
struct YouTubeEmbedRoutes: Sendable {
    func handle(_ request: Request) async -> Response {
        guard request.method == "GET" else { return .rejected("这个接口只收 GET", status: 405) }
        guard let video = request.query["v"], YouTubeEmbed.isVideoId(video) else { return .rejected("没有这个视频", status: 404) }
        let headers = [("Content-Type", "text/html; charset=utf-8"), ("Cache-Control", "no-store"),
                       ("Referrer-Policy", "strict-origin-when-cross-origin")]
        return Response(status: 200, headers: headers, body: Data(Self.page(video: video).utf8))
    }

    /// 中转页：编号前面查过只有字母、数字、- 和 _，原样写进去
    static func page(video: String) -> String {
        """
        <!doctype html>
        <html lang="zh-CN">
        <head>
        <meta charset="utf-8">
        <style>html, body { margin: 0; height: 100%; overflow: hidden; background: #000; } #player { position: absolute; inset: 0; }</style>
        </head>
        <body>
        <div id="player"></div>
        <script>
        (() => {
          const video = "\(video)";
          const tell = (message) => parent.postMessage({ himind: "youtube", ...message }, "*");
          let player = null;
          let timer = 0;
          const tick = () => tell({ type: "time", at: player.getCurrentTime() });
          window.onYouTubeIframeAPIReady = () => {
            player = new YT.Player("player", {
              videoId: video,
              width: "100%",
              height: "100%",
              playerVars: { playsinline: 1, rel: 0, hl: "zh-CN", origin: location.origin },
              events: {
                onReady: () => tell({ type: "ready", duration: player.getDuration() }),
                onStateChange: (event) => {
                  clearInterval(timer);
                  if (event.data === 1) timer = setInterval(tick, 250);
                  tell({ type: "state", state: event.data });
                  tick();
                },
                onError: (event) => tell({ type: "error", code: event.data }),
              },
            });
          };
          addEventListener("message", (event) => {
            const message = event.data;
            if (event.source !== parent || message?.himind !== "youtube" || !player?.seekTo) return;
            if (message.type === "seek") {
              player.seekTo(Number(message.at) || 0, true);
              player.playVideo();
            }
          });
          const api = document.createElement("script");
          api.src = "https://www.youtube.com/iframe_api";
          api.onerror = () => tell({ type: "offline" });
          document.head.append(api);
        })();
        </script>
        </body>
        </html>
        """
    }
}
