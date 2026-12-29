import Foundation
import Shared

// 配图在资料库这一头（提示词第 12 张）：一篇收藏里有哪几条提示词、哪几张图，配好了换上。怎么看图在 PromptMatcher，怎么配在 PromptMatch。
extension Library {
    /// 一篇收藏里配图要用的
    struct PromptScene: Sendable {
        /// 要图、要视频的一条
        struct One: Sendable {
            let id: Int64
            let text: String
            let film: Bool
            /// 整理时模型说的，和现在放着的
            let said: [PromptRecords.Said]
            let media: [PromptRecords.Medium]
            /// 用户自己挑过图
            let fixed: Bool

            /// 自己有视频了，不用再配
            var filmed: Bool { said.contains { [.video, .cover].contains($0.role) } && (film || !said.contains { $0.role == .image }) }
        }

        let text: PromptText
        let prompts: [One]
        /// 已经在电脑上的图和封面：下载地址 → 在哪
        let files: [String: URL]
        /// 每张图里认出来多少字
        let words: [String: Int]
    }

    func promptScene(_ item: Int64) throws -> PromptScene {
        let source = try promptSource(item), prompts = database.prompts
        return .init(text: source.text, prompts: try prompts.rows(of: item).filter { [.image, .video].contains($0.kind) }.map { row in
            .init(id: row.id, text: row.text, film: row.kind == .video, said: try prompts.said(of: row.id), media: try prompts.media(of: row.id),
                  fixed: row.edited.contains(.picture))
        }, files: try promptFiles(of: item).filter { FileManager.default.fileExists(atPath: $0.value.path) },
                     words: KnowledgeText.seen(in: source.folder).mapValues { PromptFinding.key($0).count })
    }

    /// 整理好了、还没照这一版配过图的收藏
    func unmatchedPrompts(before version: Int) throws -> [Int64] { try database.promptJobs.unmatched(before: version) }

    func downloadingPictures(of item: Int64) throws -> Bool { try database.downloads.downloading(item: item) }

    /// 配好的换上，换下来的文件拿掉；回哪几条变了。配的时候用户自己挑了图的不动
    func keepPromptMatch(_ item: Int64, _ found: [Int64: [PromptRecords.Medium]], version: Int) throws -> [Int64] {
        var replaced: [Int64: [PromptRecords.Medium]] = [:]
        try database.together {
            for row in try database.prompts.rows(of: item) where !row.edited.contains(.picture) {
                if let media = found[row.id] { replaced[row.id] = try database.prompts.change(media, of: row.id) }
            }
            try database.promptJobs.match(item, version)
        }
        for (id, had) in replaced { dropPromptFiles(had, of: id) }
        return replaced.keys.sorted()
    }
}
