import Foundation
import Shared

// 窗口能要、助手不替他点的那些路，各写明为什么（docs/adr/0031）。新加一条路，要么在各类里登记一样，要么写在这里：DeedsTests 守着。
extension Deeds {
    struct Kept: Sendable {
        let why: String, paths: Set<String>
    }

    /// 改设置那条路里不替他改的几项：快捷键要按着键录，带他到「设置/快捷键」
    static let settingsKept: Set<String> = ["shortcuts"]

    static let kept: [Kept] = [
        .init(why: "要填密钥、密码，会把钥匙交出来，或者要他自己登录：带他到那一页", paths: [
            ChatGPTAPI.signIn, ChatGPTAPI.cancel, GitHubStarsAPI.key, TelegramAPI.token, ModelSharingAPI.key, ReadingAPI.guide,
            BackupAPI.add, BackupAPI.test, BackupAPI.password, BackupAPI.changePassword, RestoreAPI.check, RestoreAPI.start,
        ]),
        .init(why: "要看着挑的：图标、画好的几张、整理好的样本、试着画的一张", paths: [CategoryAPI.icon, ProjectReworkAPI.samples, HiGitHubAPI.look, AIModelAPI.draw]),
        .init(why: "已经有别的单子管着：找、读、改收藏、改分类、改提示词、改知识库、撤回", paths: Set([
            WindowAPI.items, WindowAPI.counts, WindowAPI.lookup, ItemDetail.path, NoteAPI.path, SemanticAPI.path, SemanticAPI.mediaPath, TrashAPI.trash,
                TrashAPI.undo,
            CategoryAPI.remove, CategoryAPI.move, CategoryAPI.note, CategoryAPI.rename, CategoryAPI.file, ReasonAPI.mark, PromptAPI.edit, PromptAPI.star,
                PromptAPI.trash,
            KnowledgeAPI.tree, KnowledgeAPI.branch, KnowledgeAPI.topic, KnowledgeAPI.topics, KnowledgeAPI.entry, KnowledgeAPI.entries, KnowledgeAPI.find,
            KnowledgeAPI.item, KnowledgeAPI.original,
        ])),
        .init(why: "助手自己的：说话、改动、报告、每日检查", paths: [
            AssistantAPI.talk, AssistantAPI.line, AssistantAPI.say, AssistantAPI.stop, AssistantAPI.fresh, AssistantAPI.past, AssistantAPI.reopen,
                AssistantAPI.undo,
            AssistantAPI.deed, AssistantFormAPI.fill,
            ReportAPI.one, ReportAPI.undo, EditAPI.list, EditAPI.one, EditAPI.undo, EditAPI.redo, EditAPI.pick, CheckAPI.decline,
        ]),
        .init(why: "存到知识库写 keep 那种单子，和窗口里点的一样：摆一屏给他点；照方向拆开的那一套，助手不用", paths: [
            AssistantFormAPI.keep, KnowledgeAPI.extract, KnowledgeAPI.extractPlan, KnowledgeAPI.extractCancel, KnowledgeAPI.extractRetry,
        ]),
        .init(why: "会带出标了「不给其他 AI 看」的收藏", paths: [KnowledgeAPI.waiting, KnowledgeAPI.recent]),
        .init(why: "几条一起的那条路管着了", paths: [TranscribeAPI.start, ProjectCoverAPI.draw]),
        .init(why: "只给窗口画、放、拖的", paths: [
            ContentPaths.path, WechatVideoAPI.play, LocalFilesAPI.kinds, SettingsAPI.library, KnowledgeAPI.extractHeard, KnowledgeAPI.extractTry,
        ]),
    ]
}
