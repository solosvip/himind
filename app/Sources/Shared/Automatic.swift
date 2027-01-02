/// himind 自己会做的几样，设置里各有一个开关（待定第 302 张）。默认都开着；关了只等用户点，手动的那一半照旧。
/// 以后加一样自动做的：这里加一个，做之前问一句 Library.automatic，设置里加一行。
extension SettingsAPI {
    public enum Automatic: String, Codable, Sendable, CaseIterable {
        /// 新收藏归类
        case filing
        /// 认新收藏图里的字（图片文字第 01 张）
        case pictures
        /// GitHub 项目写中文介绍
        case intros
        /// 新收藏里有没有提示词
        case prompts
        /// 每日检查
        case check
        /// 每月一回恢复演练
        case drill
        /// 助手要用的时候上网搜、打开网页
        case web
    }
}
