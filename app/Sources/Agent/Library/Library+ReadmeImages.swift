import Foundation

// 以前存的 GitHub 项目补下说明书里的图，资料库这边的几步（GitHub这条线第 18 张；谁来做在 ReadmeImages）
extension Library {
    /// 核心库 settings 里记「说明书里的图排过了」的那一格
    private static let readmeImagesKey = "github_readme_images"

    /// 还没排过、GitHub 的图片勾着下载
    func wantsReadmeImages() throws -> Bool {
        try database.setting(Self.readmeImagesKey) == nil && downloadsMedia(.github).contains(.image)
    }

    func projectsWithMisnamedVectors() throws -> [Int64] { try database.backfill.misnamedVectors(source: Source.github.id) }

    /// 照原始数据重写一遍，名字就对了
    func renameVectors(item: Int64) throws {
        guard let found = try database.detailItem(item), !found.needsCompletion else { return }
        let home = root.appending(path: found.folder, directoryHint: .isDirectory)
        guard let raw = try existingRawData(in: home) else { return }
        try rebuild(item: item, source: .github, raw: raw, saved: found.savedAt, in: home, rule: .init(download: try downloadsMedia(.github)))
    }

    /// 只记了地址的都排进慢慢下；用户暂停着的照旧暂停。改名字那一会儿用户可能刚去掉 GitHub 那个勾，排之前再看一次
    func queueReadmeImages() throws {
        guard try wantsReadmeImages() else { return }
        try countingBackfill { try database.backfill.enqueue(.init(images: [Source.github.id], videos: []), at: now()) }
        try database.setSetting(Self.readmeImagesKey, "1")
    }
}
