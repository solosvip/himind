import Foundation

// Instagram 的图和视频（Instagram这条线第 02 张）：核心库里记的不是能直接要的地址（InsMedia），真下的时候照这条存着的原始数据换成带签名的。
extension Library {
    /// 过期了的抛为什么；这条里没有它、原始数据读不懂的抛地址无效。没下成的重新抓取以后有了新地址，自己接着下
    func insAddress(_ media: InsMedia, item: Int64) throws -> String {
        guard let found = try database.detailItem(item), let adapter = source(found.source)?.adapter as? InsAdapter,
              let raw = try existingRawData(in: root.appending(path: found.folder, directoryHint: .isDirectory)),
              let signed = adapter.signed(media, in: raw) else { throw MediaFetcher.Failure(description: "地址无效：\(media.address)") }
        guard !InsMedia.isExpired(signed, at: now()) else { throw MediaFetcher.Failure(description: InsMedia.expired) }
        return signed
    }
}
