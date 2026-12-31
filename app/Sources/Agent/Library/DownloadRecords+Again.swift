import Foundation

extension DownloadRecords {
    /// 记成没下成的这几件重新排队（Downloads 隔一会儿自己再下）；已经下好的、又排上的不动
    func again(_ targets: [Job.Target], at time: Date) throws {
        let stamp = SQLite.Value.text(CoreDatabase.timestamp(time))
        try database.transaction {
            for target in targets {
                switch target {
                case .file(let item, let url):
                    try database.execute("UPDATE files SET state = 'pending', updated_at = ? WHERE state = 'failed' AND item_id = ? AND url = ?",
                                         [stamp, .integer(item), .text(url)])
                case .avatar(let source, let author):
                    try database.execute("UPDATE avatars SET state = 'pending', updated_at = ? WHERE state = 'failed' AND source = ? AND author_id = ?",
                                         [stamp, .text(source), .text(author)])
                }
            }
        }
    }
}
