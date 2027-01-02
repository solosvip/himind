import Foundation

// 给其他 AI 看一条收藏的全文（知识库第 07 张）：和拆解时给 AI 看的同一份（KnowledgeText：正文、视频文字、图里的字）；
// 写进过知识库的，前面先写能信多少、哪几句有问题（第 16 张）。
// 不写 内容.md 在电脑上哪里：照它找得到整个资料库，用户挡住的几条也在里面。
extension Library {
    /// key 是「来源/平台编号」。在废纸篓里、彻底删了、用户标了不给其他 AI 看的，一律当没有
    /// studied：拿去整理进知识库的，评论区里别人说的去掉
    func itemForReader(_ key: String, studied: Bool = false) throws -> String {
        try checkReadable(key)
        let text = try knowledgeText(of: key, studied: studied).text, parts = key.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return text }
        let page = try knowledge.readerGate().original(knowledgeOriginal(source: parts[0], sourceId: parts[1]))
        return ReaderPages.judged(page).map { $0 + "\n\n## 原文\n\n" + text } ?? text
    }

    /// 其他 AI 看得到这一条（不在废纸篓里、没标着不给看）；看不到的照没有回
    func checkReadable(_ key: String) throws {
        guard let id = try extractItem(key), try database.marks.states([id])[id]?.withheld == false else {
            throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除")
        }
    }

    // MARK: - 让不让往里存

    private static let savingKey = "library_readers_save"

    /// 「允许其他 AI 存入」：默认不允许
    func readersMaySave() throws -> Bool { try database.setting(Self.savingKey) == "on" }

    func setReadersMaySave(_ on: Bool) throws {
        try database.setSetting(Self.savingKey, on ? "on" : "off")
        AgentLog.write("其他 AI 存入：\(on ? "打开" : "关掉")了")
    }
}
