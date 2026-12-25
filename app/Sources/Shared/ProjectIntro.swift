import Foundation

// 一个 GitHub 项目的中文介绍（GitHub这条线第 06、08 张）：HiGitHub 写好的搬过来，以后新收的由 AI 写，两边同一个样子。
// 存在收藏文件夹隐藏的 .介绍.json（GitHubIntro），跟着「存下了什么」（SavedArticle.Project）交给窗口。
// 网页照同一份格式读（web/src/bridge/lib/articleProtocol.ts）。
public struct ProjectIntro: Codable, Sendable, Equatable {
    /// 一句话：墙上那一句也是它
    public var line: String
    /// 是什么：一小段
    public var about: String
    /// 能做什么
    public var abilities: [String]
    /// 什么时候用得上
    public var scenes: [String]
    /// 怎么用上；HiGitHub 早先写的没有这一样
    public var usage: Usage?
    /// 别人会怎么叫它（忘了名字时靠它找）；早先写的没有，是空的
    public var aliases: [String]
    /// 用途标签
    public var tags: [String]
    /// 技术标签（用什么做的）
    public var tech: [String]
    /// 用户自己改过的几样（第 13 张）：AI 重写、再导入时都不盖。没改过不写
    public var edited: [Part]?

    /// 用户能自己改的几样
    public enum Part: String, Codable, Sendable, CaseIterable {
        case line, about, abilities, scenes, tags, tech
    }

    public struct Usage: Codable, Sendable, Equatable {
        /// 是什么形式的东西：网页、桌面软件、手机 App、命令行、浏览器插件、代码库、AI 技能包、资料
        public var forms: [String]
        /// 要自己搭起来才能用
        public var selfHost: Bool
        /// 主要功能要先填密钥、令牌
        public var needsKey: Bool

        public init(forms: [String], selfHost: Bool, needsKey: Bool) {
            self.forms = forms
            self.selfHost = selfHost
            self.needsKey = needsKey
        }
    }

    public init(line: String, about: String, abilities: [String] = [], scenes: [String] = [], usage: Usage? = nil,
                aliases: [String] = [], tags: [String] = [], tech: [String] = [], edited: [Part]? = nil) {
        self.line = line
        self.about = about
        self.abilities = abilities
        self.scenes = scenes
        self.usage = usage
        self.aliases = aliases
        self.tags = tags
        self.tech = tech
        self.edited = edited
    }
}
