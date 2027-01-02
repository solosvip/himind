import Foundation

/// 把一条收藏里还没认过的图认一遍：一张一张认，认一张记一张（真拆和试跑走同一套）
struct ExtractPictures {
    let library: Library
    let reader: any PictureReading

    /// 回几张图没看到（不在这台电脑上、读不开的）；going 说不做了就停，回 nil
    func read(_ item: Int64, going: @Sendable () async throws -> Bool) async throws -> Int? {
        let pictures = try await library.extractPictures(item)
        var unseen = pictures.unseen, read = 0
        for picture in pictures.todo {
            guard try await going() else {
                if read > 0 { try await library.picturesRead(item) }
                return nil
            }
            do {
                let words = try await reader.read(pictures.folder.appending(path: picture.path))
                try await library.keepPictureText(picture.url, words, in: pictures.folder)
                read += 1
            } catch is CancellationError {
                return nil
            } catch {
                AgentLog.write("拆：\(picture.path) 里的字没认出来：\(error)")
                unseen += 1
            }
        }
        if read > 0 { try await library.picturesRead(item) }
        return unseen
    }
}
