import Foundation

/// 让画图的模型画一张项目封面时说的话（GitHub这条线第 09 张）：HiGitHub 里试了几版、一直在用的那一版。
/// 不指定画风，只说这张图是干什么用的、不要什么；{项目名}、{项目介绍} 换成那个项目自己的。
enum CoverPrompt {
    static let standard = """
        生成这个 GitHub 开源项目的封面图，比例2:1。
        项目名称：{项目名}
        项目介绍：{项目介绍}

        这张图是这个项目在 GitHub 上的封面（仓库的 Social preview：在 GitHub 上分享仓库链接、出现在各种推荐卡片顶部时显示的那张横图），\
        要让刷到它的开发者一眼认出这个项目、想点进来看。

        1. 这是一张封面，不是宣传海报或信息图：画面围绕一个最核心的视觉展开，主次分明，留出呼吸的空间。
        2. 项目名称是画面里唯一的文字，清晰、拼写正确。
        3. 不要：罗列功能、数字统计、按钮、一排排图标、说明小字、GitHub 标志、「Open Source」字样。
        4. 不要：机器人、AI 美女脸、发光粒子、霓虹渐变。
        5. 画面要让人一眼看出这个项目是干什么的：表现它真正在做的事、它解决的那个问题被解决的那一刻；\
        可以用产品本身的样子（界面或它产出的东西）的一个精炼特写，只取最能说明问题的那一处。
        6. 不要：照项目名的字面意思画（名字叫 magpie 就画一只喜鹊）；不要大片风景当背景（山峦、云海、日出日落）；\
        不要「一个人背对镜头眺望远方」这种空镜头。
        """

    static func filled(_ template: String = standard, name: String, about: String) -> String {
        template.replacingOccurrences(of: "{项目名}", with: name).replacingOccurrences(of: "{项目介绍}", with: about)
    }

    /// 设置里「试画一张」用的：编的一个项目
    static let sample = filled(name: "recipe-box", about: "把手写的家传菜谱拍下来，自动整理成能搜索、能按人数换算用量的食谱，做饭时放大显示当前这一步。")
}
