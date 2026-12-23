import Foundation
import Shared

// 公众号小绿书的图文详情（NoteAPI，公众号这条线第 08 张）：照原始数据里插件交来的图和字现算。
// 图下好的给本机那一份，没下的、在下的、没下成的给原网站的地址（和 内容.md 一样，刚存下马上看不裂图）。
extension WechatAdapter {
    func note(_ raw: JSONValue, id: Int64, lookup: DetailLookup) -> NoteAPI.Reply? {
        guard let article = try? WechatArticle(raw["article"]), case .pictures(let pictures, let text) = article.kind else { return nil }
        let images = pictures.map { picture in lookup.noteImage(url: picture.url, width: picture.width, height: picture.height) }
        return NoteAPI.Reply(id: id, text: text, images: images)
    }
}
