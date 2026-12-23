import Foundation

// 看大图里存只记了原地址的图（OriginalRoutes，待定第 42 张）：核对这个地址是哪条收藏里的一张图或一段动图。
extension Library {
    func original(at src: String) throws -> DownloadRecords.Original? {
        try database.downloads.original(at: src)
    }
}
