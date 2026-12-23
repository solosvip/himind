import Foundation

// 本地语音识别要下的都从哪下、什么版本（视频转文字第 03 张，照 实验/转文字测评 测过的那一套：2026-11-25 用户定用 Qwen3-ASR 1.7B 的 8 位版）。
// uv、Python、镜像和库的版本单是几个本地模型共用的那份（RuntimeSources.live）；这里是它要哪几样库（MLX、mlx-audio，跑在 Apple 芯片的显卡上）和模型。
// 模型 Apache-2.0，魔搭上有同一份（每个文件带 sha256）。
enum SpeechSources {
    static let live = ModelDownloads(
        runtime: .live,
        packages: ["mlx", "mlx-audio", "transformers", "numpy"],
        warm: ["mlx.core", "mlx_audio.stt"],
        model: [.modelScope(URL(string: "https://modelscope.cn")!), .huggingFace(URL(string: "https://hf-mirror.com")!)],
        modelID: "mlx-community/Qwen3-ASR-1.7B-8bit",
        // 库是实验环境 venv 量的（0.48 GB），模型是魔搭清单的合计（2.47 GB）
        sizes: .init(python: 80_000_000, packages: 480_000_000, model: 2_470_000_000))

    /// himind 自己怎么转的号（先听语言再转、每 30 秒一段、限字数、少重复、复读收掉，LocalSpeech）：改了转法加一，
    /// 共享出去的版本跟着变（本地模型共享第 04 张）
    static let revision = 1
}
