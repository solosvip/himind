import Foundation

/// X 有时只给视频的封面，不给视频在哪：2026-12 试过几天的新网页，点开的那条推文就是这样。存下来的只有一张封面，放不了、下不了。
/// 这里只管认：哪几条推文缺，从免费接口另拿到的，照封面对上是哪一段，把地址补进原始数据，别的一个字不动。
enum XLostVideos {
    /// 有视频缺地址的推文编号，引用的那条也算；照原来的先后
    static func tweets(in raw: JSONValue) -> [String] {
        var found: [String] = []
        walk(raw["tweets"], in: nil) { entity, tweet in
            if lacks(entity), let tweet, !found.contains(tweet) { found.append(tweet) }
        }
        return found
    }

    /// 补上地址的那一份；一段都没对上是 nil
    static func filled(_ raw: JSONValue, from fresh: [JSONValue]) -> JSONValue? {
        var whole: [String: JSONValue] = [:]
        walk(.array(fresh), in: nil) { entity, _ in
            if let cover = cover(entity), hasAddress(entity) { whole[cover] = entity }
        }
        guard !whole.isEmpty, case .object(var fields) = raw else { return nil }
        var count = 0
        fields["tweets"] = fill(raw["tweets"], from: whole, &count)
        return count > 0 ? .object(fields) : nil
    }

    private static func fill(_ value: JSONValue, from whole: [String: JSONValue], _ count: inout Int) -> JSONValue {
        switch value {
        case .array(let list): return .array(list.map { fill($0, from: whole, &count) })
        case .object(let fields):
            if lacks(value), let found = cover(value).flatMap({ whole[$0] }) {
                count += 1
                return value.merged(with: .object(["video_info": found["video_info"], "expanded_url": found["expanded_url"]]))
            }
            return .object(fields.mapValues { fill($0, from: whole, &count) })
        default: return value
        }
    }

    /// 一段段媒体，连它写在哪条推文里
    private static func walk(_ value: JSONValue, in tweet: String?, _ see: (JSONValue, String?) -> Void) {
        switch value {
        case .array(let list): for one in list { walk(one, in: tweet, see) }
        case .object(let fields):
            guard cover(value) == nil else { return see(value, tweet) }
            let here = fields["legacy"] == nil ? tweet : value["rest_id"].string ?? tweet
            for key in fields.keys.sorted() { walk(fields[key]!, in: here, see) }
        default: break
        }
    }

    /// 是视频、动图的，它的封面
    private static func cover(_ value: JSONValue) -> String? {
        guard ["video", "animated_gif"].contains(value["type"].string) else { return nil }
        return value["media_url_https"].string
    }

    private static func hasAddress(_ entity: JSONValue) -> Bool { entity["video_info"]["variants"].array?.isEmpty == false }
    private static func lacks(_ value: JSONValue) -> Bool { cover(value) != nil && !hasAddress(value) }
}
