import Foundation

// 导入旧推文数据库（第 35 张工单，OldTweetImporter）的进度记在核心库的 settings 表里一行：关掉再开还在，备份时跟着核心库走。
// 里面写什么由导入那边定，资料库只管存取。
extension Library {
    private static let importKey = "old_tweets_import"

    func importRecord() throws -> String? {
        try database.setting(Self.importKey)
    }

    func setImportRecord(_ value: String) throws {
        try database.setSetting(Self.importKey, value)
    }
}
