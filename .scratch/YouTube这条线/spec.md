# YouTube 这条线

Status: ready-for-agent
来源：2026-11-25 用户问「在 YouTube 页面一键把内容保存到 himind？保存过来以后还要再下载怎么办？」（第 01 张）；2026-12-16 用户说「小红书做好了，你还可以做 reddit 和 youtube，抖音」，
同一天在问答台定了视频不下、字幕优先、嵌官方播放器（20261216-100513-d3ed，记在第 01 张）。2026-12-17 用户补充（问答台 48bb）：新平台把视频转文字这类已经有的本事一起做好，不拆到后面。
2026-12-17 晚用户在问答台定了余下几件（4d61：没字幕的借 Chrome 里的登录下声音来转、评论不存、按钮只放视频页和 Shorts、按钮放哪两张小样；
db37：在 himind 里登录一次 YouTube、详情里直接放），记在第 01、02、05 张，正文已照改。

## Problem Statement

用户在电脑上看 YouTube 的教程、访谈、演讲，看到好的想存下来，以后按视频里说的话找到、给 AI 读。现在：

- YouTube 自己的「稍后观看」、收藏只是一串视频，搜不了视频里说的话，也进不了 himind 的搜索。
- 视频动辄十几分钟，想找回其中一句话只能重看。
- 外文视频的标题、简介、评论要翻译着看。
- himind 里 YouTube 的列表照新原型写好了一直藏着；插件不认 YouTube，后台不收 YouTube。
- 手机上把 YouTube 视频分享给 himind，只会进收件箱当「其他网站的链接」，存不了。

## Solution

**在 Chrome 里存**

- 插件认得打开的视频页（youtube.com/watch?v=…）和 Shorts 页（youtube.com/shorts/…），首页、搜索结果、频道页的卡片上不放（4d61 定：卡片上存下的是半截）。
  视频页：标题下面那一排「分享」后面，和 YouTube 那几颗一样的 40 灰圆钮，里面 himind 的黑圆箭头，不写字；
  Shorts：右边那一列「分享」下面，48 灰圆钮，下面一行字写「himind」（那一列已经有一项叫「保存」）。两处都照第 02 张的小样（4d61 第 4、5 题都选 A）。
  存好了变勾、没存上红叹号，转圈和提示跟推文、抖音、Reddit 一样。
- 存的是页面已经有的：标题、频道（名字、头像）、发布时间、时长、播放数、点赞数、简介（带链接）、章节、封面；字幕（人工的优先，没有用自动生成的）。
  评论不存，只存视频本身（4d61 第 2 题选 B，推荐的是存）。
- 字幕：直接拿字幕地址去要会拿到空的（YouTube 给字幕加了口令），插件在点保存时让 YouTube 自己的播放器打开一下字幕，把播放器要回来的那份存下，再关回用户原来的样子；字幕在视频上会闪一下。
- YouTube 点开别的视频不重新载入页面，插件跟着走：换了视频按钮就管新的这一条。
- 直播中的、会员专享、私密、要登录看年龄的视频不存，说清原因。
- 设置「浏览器插件」页加「YouTube」自动保存，默认关：开着时打开一个视频就存；Shorts 往下刷到的每一条都存（和抖音推荐一样）；同一个标签页里同一条只自动存一回。

**视频文字**

- 存下的字幕就是这条的视频文字：能按字搜、按意思搜，能整理成整理稿，和推特、抖音转写出来的一样；详情里写着是「人工字幕」还是「自动字幕」。
- 没有字幕的少数视频（作者关了、纯音乐、刚发还没配好）：himind 借用户 Chrome 里的 YouTube 登录，临时下声音来转，转完删掉（4d61 第 1 题选 B，推荐的是先不转）。
  要一个下载工具（yt-dlp，加它官方的解题脚本和一个跑 JavaScript 的程序），隔一两周跟着 YouTube 更新；第一次用时 macOS 弹窗问能不能读 Chrome 的登录。见第 08 张。

**在 himind 里看**

- 侧栏亮出「YouTube」；列表照新原型视频那种封面网格（和抖音一样，YouTube 是横的）。
- 详情照视频详情那一份（media-detail：播放区停在顶上跟着缩、文字稿），播放区放 YouTube 官方播放器在线放（要联网，可能有广告）；点文字稿的时间跳过去。
  播放器嵌在后台本机地址给的一个中转页里（himind 自己的网址前缀不带来源，YouTube 不认；12-17 实测中转页放得起来），还在窗口那一整张网页里。
  YouTube 拦了（「请登录，以便我们确认你不是聊天机器人」，看网络时有时无）：那一块换成封面和「去 YouTube 看」（在 Chrome 里放）；
  用户定了「在 himind 里登录一次 YouTube」（db37 选 B），登不登得上、登录带不带得进播放器，等用户在试验窗口里试过再定（问答台 dde1，第 05 张）。
- 视频不下到资料库（12-16 定）；封面、频道头像存下。设置「下载媒体」里 YouTube 那一行视频那格不能勾，写「YouTube 的视频不下载，在线放」。
- 作者不许在别处放的，播放区放封面和「去 YouTube 看」。视频被删、设成私密以后在线放不了，封面、字幕、简介、评论都还在。
- 外文视频的标题、简介点「翻译」（照 Reddit 那一套）；译文存下，内容.md 加「译文」一节。字幕不翻（整理稿照视频转文字那一套写）。
- 资料库里这条有一份 内容.md；能搜、按意思搜、标星、放进分类、复制给 AI。

**从手机发来的链接**

- 用快捷指令或 Telegram 发来的 YouTube 链接（youtube.com/watch?v=、m.youtube.com、youtu.be/编号、/shorts/编号、/live/编号）进收件箱，那一行写「YouTube 视频」；
  在 Chrome 里打开存好以后按视频编号划掉；存过的不进收件箱。这些链接里都写着视频编号，不用上网问。

## User Stories

1. 作为资料库主人，我想要在 YouTube 视频页上点一下就存进 himind，以便不用复制链接、不用切窗口。
2. 作为资料库主人，我想要 Shorts 也能存，以便短的也留得住。
3. 作为资料库主人，我想要存下视频的字幕当视频文字，以便按视频里说的话搜到它。
4. 作为资料库主人，我想要人工字幕优先、没有才用自动的，以便视频文字尽量准。
5. 作为资料库主人，我想要在 himind 里直接放这个视频，以便不用回浏览器。
6. 作为资料库主人，我想要点文字稿里的一句跳到那一秒，以便快速回看那一段。
7. 作为资料库主人，我想要作者不许在别处放的视频给我一个「去 YouTube 看」，以便知道为什么放不了、点一下就去看。
8. 作为资料库主人，我想要视频没了以后标题、简介、字幕都还在，以便存下的东西不跟着丢。
9. 作为资料库主人，我想要存下章节，以便看清一个长视频讲了哪几段。
10. （作废，12-17 用户定评论不存）作为资料库主人，我想要存页面上已经显示的评论。
11. 作为资料库主人，我想要外文视频的标题、简介能翻译，以便看得懂。
12. 作为资料库主人，我想要设置里打开 YouTube 自动保存，以便看过的都留下。
13. 作为资料库主人，我想要手机上分享给 himind 的 YouTube 链接进收件箱，回电脑在 Chrome 里打开就存，以便手机上看到的也能存。
14. 作为资料库主人，我想要直播中、会员专享、私密的视频不存、说清原因，以便不会存进一条空的。
15. 作为资料库主人，我想要插件除了让播放器要一次字幕，不向 YouTube 多要任何东西，以便不连累我的 Google 账号。
16. 作为资料库主人，我想要存下的东西照别的来源一样写进 内容.md、能复制给 AI，以便给 AI 读。

## Implementation Decisions

### 插件
- YouTube 单独一个平台模块，和推特、公众号、小红书、抖音、Reddit 并列；按钮外观、提示、保存流程用通用的那一套，按钮的样子和位置照第 02 张定的，数值记进插件的视觉令牌。
- 页面那一层（MAIN world，document_start）照推特、抖音的做法：记下页面自带的 ytInitialPlayerResponse、ytInitialData，和 YouTube 换视频时自己要的 /youtubei/v1/player、/youtubei/v1/next 的回复；
  评论不存（12-17 定），插件不读 /youtubei/v1/next。
- 字幕：点保存时页面那一层叫播放器（#movie_player）装上字幕模块、选一条字幕轨（captionTracks 里：人工的、和视频原声语言 defaultAudioLanguage 一样的优先；没有就第一条人工的；再没有用自动的 kind=asr），
  播放器自己带口令（pot）去要 /api/timedtext，回来时看一眼留下（json3）；要到以后照原样关回去，YouTube 为此新记的字幕偏好（localStorage 的 yt-player-caption-sticky-language、yt-player-caption-persistence）也还原。
  几秒没要到就不带字幕存（详情里写「没拿到字幕，点重新抓取再试」）。
- 编号用视频编号（11 位）；问 himind 存过没有用它；Shorts 和普通视频是同一种编号。
- 存的时候页面上的数据对不上当前在放的视频（换视频时数据还没回来）就先不存，提示稍等再点。

### 后台
- 收件加 YouTube 来源：一个视频一条收藏，kind 是 video；存放位置：资料库「收藏/YouTube/@频道/<日期> <标题开头>/」，和推特、抖音、Reddit 一样按作者（频道）分。
- 封面下到资料库（不管「下载媒体」怎么勾，和 Reddit 视频的封面一样）；频道头像照推文的做法。视频不下（Source.youtube 的 videos 关着），列表、详情的视频格子写在线放的地址。
- 字幕存成视频文字：照视频转文字那份的格式（一段一段，带开始时间），记它是人工字幕还是自动字幕；不进转文字的队列；整理稿照那一套（有整理模型就整理，整理时跟模型说是 YouTube 上的一个视频）。
  json3 的每个 event 是一段（tStartMs、dDurationMs、segs 拼起来）；自动字幕一句话被拆成很多小段，按停顿并成句子再存。
- 章节从 ytInitialData 里 YouTube 自己拆出来的章节（macroMarkersListItemRenderer：时间、标题）读；没有就没有。
- 翻译：照 Reddit 那套 SourceAdapter.translationUnits：标题和简介一回翻；字幕不翻。后台收评论、翻评论的本事第 03 张已经做了，留着不删，插件不发评论。
- 内容.md：标题、频道、发布时间、时长、原文链接、简介、章节（时间 + 标题）、视频文字（带时间）；翻过的加「译文」一节。
- 手机发来的 YouTube 链接照 Reddit 的收件箱那一套：几种地址都写着视频编号，记成 www.youtube.com/watch?v=<编号>，按编号对，不用上网问。

### 窗口
- 来源名单里 YouTube 打开（现在藏着）；列表照现在写好的视频封面网格。
- 详情用视频详情（media-detail），播放区换成 YouTube 官方播放器：
  - 开工先在检查版 himind 里实测官方播放器能不能嵌在 himind 的界面里（himind://app 的网页里嵌 youtube.com/embed 的框）。2026-12-17 在不显示的网页视图里试过几种放法
    （实验/YouTube内嵌播放/试放.swift）：「单独一个网页视图直接打开播放器、带上来源」每回都放得起来；嵌在自己网址前缀的网页里的几回都没放起来，但不显示的窗口里播放器会被系统压着，没试出准话。
    嵌不进就由外框在播放区那一块单独放一个网页视图（和 docs/adr/0005、0008、0009「窗口里全是一个网页」不一样的一处，要先写架构决策）。
  - 点文字稿的时间跳过去（播放器的 seekTo）；放到哪一句，文字稿那一句跟着亮，和本机视频一样。
  - 不许别处放的（存的时候记下 playabilityStatus.playableInEmbed）放封面和「去 YouTube 看」。
- 「翻译」那一行、数字那一行、himind 信息（item-info）照 Reddit 详情、推文详情那几块公用的写法和令牌；没有评论区。

### 术语
- 视频：YouTube 的一条（含 Shorts）。界面上照来源名单写「视频」。
- 频道：YouTube 上发视频的那个号（作者）。
- 字幕：人工字幕（作者传的）、自动字幕（YouTube 自己认出来的）。存下以后就是这一条的「视频文字」。

## Testing Decisions

- 插件：照抖音的做法，一份编的仿 YouTube 数据（照真页面的 ytInitialPlayerResponse、ytInitialData、/youtubei/v1/next、timedtext json3 的样子，内容是编的）测读数据、挑字幕轨、换视频跟着走；
  一份仿 YouTube 页面（视频页、Shorts，带一个假播放器：叫它开字幕它就去要本机的假字幕）测按钮放对位置、点了存、字幕闪一下关回去、偏好还原。
- 后台：往收件接口喂编的 YouTube 数据，查存下的条目、内容.md、封面下载、字幕变成视频文字（人工、自动、并句子）、章节、评论、翻译。
- 窗口：YouTube 详情加网页检查（检查里不连 YouTube，播放器换成一个替身，核对跳时间、不许别处放的那块）；截图对比加 YouTube 详情那一页；全链路「插件连真后台」加一串 YouTube。
- 真页面由用户在自己的 Chrome 里试（AI 不碰用户的 Chrome）；AI 在登录着的那个浏览器用户下慢慢开、只看不点地核对。

## Out of Scope

- 下载视频文件进资料库、按画面搜（12-16 定不下视频）。2026-12-18 用户在问答台 861e 选了「导出时才下」：右键「导出」时用 YouTube 工具临时下这一条、
  直接放进导出文件夹，资料库照旧不下（第 09 张）。
- 直播中的视频（直播完的回放照普通视频）、会员专享、私密、要登录看年龄的。
- 一次存整个播放列表、整个频道；导入 YouTube 自己的「稍后观看」、收藏。
- 字幕翻译成中文（整理稿照视频转文字那一套写）；YouTube Music。
- 评论（12-17 用户定不存）。

## Further Notes

**页面上有什么**（2026-12-17 在登录着的那个浏览器用户下看了一个公开的 TED 演讲 iG9CE55wbtY，登录着 Google；只看，另让播放器开过一次英文字幕；YouTube 改版会变）

- 页面自带 window.ytInitialPlayerResponse：videoDetails（videoId、title、author、channelId、lengthSeconds、viewCount、isLiveContent、shortDescription、thumbnail 几档）、
  microformat.playerMicroformatRenderer（publishDate、uploadDate、category、ownerProfileUrl、embed.iframeUrl、defaultAudioLanguage）、playabilityStatus（status、playableInEmbed）、
  captions.playerCaptionsTracklistRenderer.captionTracks（这个视频 65 条：64 条人工、1 条自动 en；每条 languageCode、kind、name、baseUrl）。
- window.ytInitialData 里有章节（macroMarkersListItemRenderer、chapterRenderer）、简介带链接的写法、点赞数、频道头像；评论不在里面，往下翻时 YouTube 另要。
- 字幕：captionTracks 的 baseUrl 带 exp=xpe，直接 fetch（带登录）回 200 但内容是空的；叫播放器选这条轨（loadModule('captions')、setOption('captions','track',{languageCode})）以后，
  播放器自己要的 /api/timedtext 带着 pot，回来 59 KB 的字幕。关回去用 setOption('captions','track',{})；YouTube 会在 localStorage 记 yt-player-caption-sticky-language、yt-player-caption-persistence。
  打开时播放器原本选着 zh-CN（翻译插件那边可能也动字幕：localStorage 里有 imt-subtitle-… 的记录），插件还原时照存之前的样子还原。
- 「显示文字记录」那条路（/youtubei/v1/get_transcript，用 ytInitialData 里的 getTranscriptEndpoint.params）照页面的参数直接要回了 400，没再试。
- 视频下面那一排：点赞/不喜欢（segmented-like-dislike-button-view-model，148×40）、后面几颗 40×40 的圆按钮（yt-button-view-model），在 #top-level-buttons-computed 里。
- 嵌官方播放器：见上面「窗口」那节的试验；试验脚本留在 实验/YouTube内嵌播放/。
- 2026-11-25 的实测（第 01 张）：不登录直接下视频 YouTube 要求登录；这条线不下视频，那些不用了。
