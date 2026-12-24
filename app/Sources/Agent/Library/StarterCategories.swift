import Foundation
import Shared

/// 自己有一套分类的来源（CategoryAPI.own），那一套先建好的几个（图片页第 02 张、GitHub这条线第 02 张）：
/// 这个来源有了第一条收藏才建，只建一回，用户删光了也不再冒出来。每个都写着收什么，自动归类照说明判断；用户都能改。
struct StarterCategories: Sendable {
    struct One: Sendable {
        let name: String
        let note: String
        /// 名字自动配不上图标的才点名一个（工具/分类图标名单.tsv）
        var icon: String?
    }

    let source: String
    /// 设置里记着「建过了」的那一行
    let started: String
    /// 建好以后一起记上的（图片的说明后来补过一回，新建的已经带着）
    var also: [String] = []
    let list: [One]

    static let all = [image, github]

    /// 照画面归类时拿说明里的几样去认（PhotoMatch）
    static let image = StarterCategories(source: "image", started: "image_categories_started", also: ["image_categories_described"], list: [
        One(name: "界面", note: "软件、网页、手机应用的界面截图"),
        One(name: "海报", note: "宣传海报：电影、展览、演出、旅行、活动"),
        One(name: "插画", note: "画出来的画：插图、绘本、数字绘画"),
        One(name: "照片", note: "相机拍的照片：人物、风景、建筑、食物、动物"),
        One(name: "图表", note: "数据图表：柱状图、折线图、饼图、流程图、信息图"),
        One(name: "字体", note: "字体样张：展示一款字体的字母、文字"),
    ])

    /// HiGitHub 的十二个（它的 category-records.ts），名字、先后一样
    static let github = StarterCategories(source: "github", started: "github_categories_started", list: [
        One(name: "AI 与智能工具", note: "大模型、智能体、AI 应用和周边工具"),
        One(name: "开发与编程", note: "编程语言、框架、代码库、命令行和开发工具"),
        One(name: "设计与创作", note: "界面设计、图标、字体，制作图片和视频的工具"),
        One(name: "内容与媒体", note: "写作、排版、阅读、播放器，下载和转换音视频", icon: "play"),
        One(name: "数据与分析", note: "数据库、采集、可视化、统计分析"),
        One(name: "自动化与效率", note: "工作流、脚本，提高效率的桌面软件和小工具"),
        One(name: "运维与部署", note: "服务器、容器、监控、网络，自己搭建的服务"),
        One(name: "安全与隐私", note: "加密、密码、漏洞、防护、隐私保护"),
        One(name: "学习与资源", note: "教程、课程、书单、资源清单"),
        One(name: "SKILL", note: "给智能体用的技能包、插件和规则"),
        One(name: "提示词", note: "提示词合集、模板和优化工具"),
        One(name: "其他", note: "以上几类都不合适的项目"),
    ])
}

extension CoreDatabase {
    /// 这个来源有收藏了，它那一套先建几个常用的。只建一回（设置里记着）；已经有自己建的就不添。这回建了回 true
    /// early：马上要搬进来一批，还没有收藏也先建（从 HiGitHub 导入，GitHub这条线第 06 张）
    func startCategories(_ starter: StarterCategories, at time: Date, early: Bool = false) throws -> Bool {
        guard try setting(starter.started) == nil, try early || categories.anyItem(of: starter.source) else { return false }
        let empty = try !categories.all().contains { $0.source == starter.source }
        if empty {
            for one in starter.list {
                let id = try categories.create(one.name, in: starter.source, at: time).id
                _ = try categories.setNote(id, to: one.note)
                if let icon = one.icon { _ = try categories.setIcon(id, to: icon) }
            }
            for key in starter.also { try setSetting(key, Self.timestamp(time)) }
        }
        try setSetting(starter.started, Self.timestamp(time))
        return empty
    }

    /// v0.4.758 建的图片那几个没带说明：名字没改过、还没写说明的补上。只补一回，用户删掉说明以后不再补
    func describeImageCategories(at time: Date) throws {
        let starter = StarterCategories.image
        guard try setting(starter.started) != nil, let described = starter.also.first, try setting(described) == nil else { return }
        for one in try categories.all() where one.source == starter.source && one.parent == nil && one.note == nil {
            if let note = starter.list.first(where: { $0.name == one.name })?.note { _ = try categories.setNote(one.id, to: note) }
        }
        try setSetting(described, Self.timestamp(time))
    }
}

extension ItemCategories {
    /// 存过这个来源的收藏没有
    fileprivate func anyItem(of source: String) throws -> Bool {
        try !database.rows("SELECT 1 FROM items WHERE source = ? LIMIT 1", [.text(source)]).isEmpty
    }
}
