import Foundation

// 语义搜索要下的都从哪下（搜索第 04 张，照 实验/外壳验证 跑通过的那一套）：uv、Python、镜像和库的版本单是几个本地模型共用的那份（RuntimeSources.live），
// 这里是它要哪几样库、它的模型，和下完试算一句时向量该有几个数。
struct SemanticSources: Sendable {
    var downloads: ModelDownloads
    /// 每段向量几个数（下完试算一句，数对了才算能用）
    var dimensions: Int

    /// 一段最多多少个 token（连检索说明和格式；模型说明写的 32K）：共享给别的程序时超过的回错不截断（docs/adr/0018）
    static let maxTokens = 32_768
    /// himind 自己怎么算向量的号（一条一条算、归一化、半精度）：改了算法加一，共享出去的版本跟着变，别的程序知道旧向量要重建
    static let revision = 1

    static let live = SemanticSources(
        downloads: ModelDownloads(
            runtime: .live,
            packages: ["torch", "torchvision", "transformers", "sentence-transformers", "qwen-vl-utils", "pillow", "numpy"],
            warm: ["torch", "transformers", "sentence_transformers"],
            model: [.modelScope(URL(string: "https://modelscope.cn")!), .huggingFace(URL(string: "https://hf-mirror.com")!)],
            modelID: "Qwen/Qwen3-VL-Embedding-2B",
            sizes: .init(python: 80_000_000, packages: 990_000_000, model: 4_270_000_000)),
        dimensions: 2048)
}
