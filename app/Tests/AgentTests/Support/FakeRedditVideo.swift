import Foundation
@testable import Agent

// 检查用的 Reddit 视频（Reddit这条线第 04 张）：假图片服务在 /vreddit/<编号>/ 下回，结构照 v.redd.it（2026-12-17 核对过一条公开视频）：
//   DASHPlaylist.mpd          清单：画面 220、720 两档 H.264，还有一档 1080 的 VP9（该跳过），声音 64、128 两档；编号以 mute 开头的没有声音那组
//   CMAF_220.mp4、CMAF_720.mp4  只有画面的真 MP4（3 秒，12 帧）
//   CMAF_AUDIO_64.mp4、_128.mp4 只有声音的真 MP4（FakeTalk 那段 3 秒的音，回 audio/mp4）
// 画面那段所有检查共用、只做一次（和 FakeImageServer 的 clip 一样）。
enum FakeRedditVideo {
    static let seconds = 3
    static let picture = Task { try await FakeImageServer.makeClip(frames: 12, timescale: 4) }

    /// 不是 /vreddit/ 下的回 nil，照别的规矩回
    static func respond(_ path: String) async -> Response? {
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count == 3, parts[0] == "vreddit" else { return nil }
        let (id, file) = (parts[1], parts[2])
        switch file {
        case DashVideo.manifestName:
            return Response(status: 200, headers: [("Content-Type", "application/dash+xml")], body: Data(manifest(sound: !id.hasPrefix("mute")).utf8))
        case "CMAF_220.mp4", "CMAF_720.mp4", "CMAF_1080.mp4":
            return Response(status: 200, headers: [("Content-Type", "video/mp4")], body: (try? await picture.value) ?? Data())
        case "CMAF_AUDIO_64.mp4", "CMAF_AUDIO_128.mp4":
            return Response(status: 200, headers: [("Content-Type", "audio/mp4")], body: (try? await FakeTalk.clip.value) ?? Data())
        default:
            return Response(status: 404)
        }
    }

    static func manifest(sound: Bool) -> String {
        func video(_ height: Int, _ bandwidth: Int, _ codecs: String) -> String {
            """
                  <Representation bandwidth="\(bandwidth)" codecs="\(codecs)" height="\(height)" mimeType="video/mp4" width="\(height * 16 / 9)">
                    <BaseURL>CMAF_\(height).mp4</BaseURL>
                  </Representation>
            """
        }
        func audio(_ rate: Int) -> String {
            """
                  <Representation audioSamplingRate="48000" bandwidth="\(rate * 1000)" codecs="mp4a.40.2" id="a\(rate)" mimeType="audio/mp4">
                    <BaseURL>CMAF_AUDIO_\(rate).mp4</BaseURL>
                  </Representation>
            """
        }
        let sounds = sound ? "    <AdaptationSet contentType=\"audio\" id=\"2\">\n\(audio(64))\n\(audio(128))\n    </AdaptationSet>\n" : ""
        return """
            <MPD xmlns="urn:mpeg:dash:schema:mpd:2011" mediaPresentationDuration="PT3S" type="static">
              <Period duration="PT3S" id="0">
                <AdaptationSet contentType="video" id="1" maxHeight="1080">
            \(video(220, 126_090, "avc1.4d401e"))
            \(video(720, 1_314_453, "avc1.4d401f"))
            \(video(1080, 2_900_000, "vp09.00.40.08"))
                </AdaptationSet>
            \(sounds)  </Period>
            </MPD>
            """
    }
}
