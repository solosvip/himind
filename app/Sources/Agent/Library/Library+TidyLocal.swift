import Foundation

// 拖进来的文件（视频、图片、文件）在整理备份、并入旧 Mac 里和别的来源不一样的两处（电脑上的文件第 07 张）：
// 文件夹叫「日期 文件名」，只在一台 Mac 上避重名，撞了的换个名字放；认「是不是同一个文件」看内容。
extension Library {
    /// folder 这个名字没人用就是它，用了的加「 2」「 3」：拖进来时起名字、放回时避开，是同一个写法
    func freeLocalFolder(_ folder: String) throws -> String {
        let parent = (folder as NSString).deletingLastPathComponent
        return parent + "/" + (try FolderName.unique((folder as NSString).lastPathComponent) { name in
            let path = parent + "/" + name
            if FileManager.default.fileExists(atPath: root.appending(path: path).path) { return true }
            return try database.folderIsTaken(path)
        })
    }

    /// 这个文件夹有主了：硬盘上里面有东西（.DS_Store 不算），或者核心库里哪一条收藏记着它
    func occupied(_ folder: String) throws -> Bool {
        let url = root.appending(path: folder)
        var directory: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &directory) {
            if !directory.boolValue { return true }
            if ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).contains(where: { $0 != ".DS_Store" }) { return true }
        }
        return try !database.tidy.items(folders: [folder]).isEmpty
    }

    /// 并过来的这一个（取回来在 staged），这台已经有了：现在就有一样的，或者这台彻底删除过它。hash 是 hashStaged 先算好的
    func alreadyHere(_ id: Int64, record: String, staged: URL, hash: String?) throws -> Bool {
        if try database.purged.recollected(record) || addedAgain(record, staged: staged) { return true }
        guard let hash else { return false }
        return try database.purged.holds(sha256: hash, except: id)
    }

    /// 并过来的拖进来的文件里，这台彻底删除过一样大的那几个：先把取回来那一份的校验值算好。几个 G 的要算好几秒，
    /// 放到资料库那条线外面算（和 discardLater 一样），窗口这时照常问得到。回：第几条 → 校验值
    func hashStaged(_ taken: [(id: Int64, file: URL)]) async throws -> [Int64: String] {
        // 刚彻底删除的，它的校验值可能还在后台算着
        await finishDiscarding()
        var hashes: [Int64: String] = [:]
        for (id, file) in taken {
            guard case .whole(let record, _)? = try database.tidy.spot(id)?.place, MergeRecords.isMerge(record),
                  let saved = try database.purged.original(record), try database.purged.holds(bytes: saved.bytes, except: id) else { continue }
            let staged = file.appending(path: saved.name)
            hashes[id] = await Task.detached(priority: .utility) { try? FileDownload.hash(staged) }.value
        }
        return hashes
    }
}
