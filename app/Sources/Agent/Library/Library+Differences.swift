import Foundation
import Shared

// 备份和本机哪里不一样（备份整理第 03 张）：资料库这边的账，Backups+Compare 比的时候来问、来记。
extension Library {
    /// 记着的全部差异
    func differences() throws -> [BackupDifferences.Row] { try database.differences.all() }

    func differenceFacts(_ folders: [String]) throws -> [String: BackupCompare.Facts] { try database.differences.facts(folders) }

    func comparedUpTo(_ destination: String) throws -> String? { try database.differences.comparedUpTo(destination) }

    func keptVersions(_ destination: String) throws -> Set<String> { try database.differences.kept(destination) }

    func unwantedKeptVersions(_ destination: String) throws -> Set<String> { try database.differences.unwantedKept(destination) }

    func forgetKeptVersions(_ times: Set<String>, destination: String) throws { try database.differences.forgetKept(times, destination: destination) }

    func differenceAnomalies() throws -> [(id: Int64, kind: BackupDifferences.Kind, path: String)] { try database.differences.anomalies() }

    /// 本机异常里还没发过系统通知的有几条收藏，记上这回说了（备份整理第 08 张：同一批只说一回）
    func tellAnomalies() throws -> Int { try database.differences.tell(at: now()) }

    /// 一次写完：比出来的几处、哪几处异常已经好了、比到哪一份、那里有哪几份留存版本。要么都记上、要么都没记（没记上下回从原来那份再比）
    func recordCompared(destination: String, snapshot: Restic.Snapshot, found: [BackupCompare.Found], bytes: [String: Int64], healed: [Int64],
                        kept: [(time: String, owned: Bool)]) throws {
        try database.together {
            try database.differences.record(found, bytes: bytes, destination: destination, at: now())
            try database.differences.forget(healed)
            try database.differences.compared(destination: destination, snapshot: snapshot, kept: kept)
        }
    }
}
