/// 另存在资料库里的一份文件在哪：提示词的 提示词.md、报告的 MD。外框拿去在访达里选中
public struct FilePlace: Codable, Sendable, Equatable {
    public var path: String
    public init(path: String) { self.path = path }
}
