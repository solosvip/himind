import Foundation

// 免费接口的长文转成 XArticle 已认得的 GraphQL 形状，原接口全文仍留在推文的 _himind_remote。
// 字段依据：FxEmbed/FxEmbed docs/specs/fxtwitter-openapi.json 的 article / ApiGif / ApiVideo。
enum XRemoteArticle {
    static func fx(_ value: JSONValue) -> JSONValue? {
        guard value.isObject else { return nil }
        var article = value.merged(with: .object(["content_state": value["content"]]))
        if value["cover_media"]["media_info"].isObject {
            article = article.merged(with: .object([
                "cover_media": .object(["media_info": media(value["cover_media"]["media_info"])]),
            ]))
        }
        if let entities = value["media_entities"].array {
            article = article.merged(with: .object(["media_entities": .array(entities.map { entity in
                entity.merged(with: .object(["media_info": media(entity["media_info"])]))
            })]))
        }
        return article
    }

    private static func media(_ info: JSONValue) -> JSONValue {
        guard let type = info["__typename"].string, ["ApiGif", "ApiVideo"].contains(type) else { return info }
        var result = info
        if info["video_info"]["variants"].array != nil {
            result = result.merged(with: .object(["variants": info["video_info"]["variants"]]))
        }
        if let poster = info["preview_image"]["original_img_url"].string ?? info["media_url_https"].string ?? info["media_url"].string {
            result = result.merged(with: .object(["preview_image": .object(["original_img_url": .string(poster)])]))
        }
        return result
    }
}
