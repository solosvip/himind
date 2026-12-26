import Foundation

// 给其他 AI 看一条收藏的全文（知识库第 07 张）：和拆解时给 AI 看的同一份（KnowledgeText：正文、视频文字、图里的字）。
// 不写 内容.md 在电脑上哪里：照它找得到整个资料库，用户挡住的几条也在里面。
extension Library {
    /// key 是「来源/平台编号」。在废纸篓里、彻底删了、用户标了不给其他 AI 看的，一律当没有
    func itemForReader(_ key: String) throws -> String {
        guard let id = try extractItem(key), try database.marks.states([id])[id]?.withheld == false else {
            throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除")
        }
        return try knowledgeText(of: key).text
    }
}
