import Foundation

// 相近的项目（GitHub这条线第 10 张）：点开一个 GitHub 项目，列出收着的别的项目里和它最像的几个。照语义搜索算好存着的那份比，不问 AI、不起模型。
// 网页经外框转过来，后台只收不带 Origin 的。网页那边照同一份写（web/src/bridge/lib/protocol.ts 的 RELATED_PATH），样例在 app/Tests/Samples/WindowMessages.json。
public enum RelatedAPI {
    /// GET ?id=<项目的编号>，回 WindowAPI.Items：最像的在前，最多 most 个，废纸篓里的不算。
    /// 都不够像、没打开语义搜索、这个项目还没算好，都回空的
    public static let path = "/v1/github/related"
    public static let most = 4
}
