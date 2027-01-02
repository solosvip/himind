# himind 设计规范

这份文件是 himind 长什么样、怎么动的唯一依据：网页原型（新原型/）照它做到定稿，正式版也照它做。

- **令牌区**（下面第一个 yaml 代码块）是全部数值的唯一来源：颜色、字号、间距、圆角、阴影、尺寸、快慢。正式版网页的 `web/src/styles/tokens.css` 由 `python3 工具/生成令牌.py` 从这里生成；只一处用的一大组颜色在组名后面写「→ 文件名」，单独生成一张颜色卡（安装引导示意图的 `guideIllustration.css`、「提示词」那一页的 `promptPage.css`、报告的 `reportPage.css`），tokens.css 不跟着变长。`新原型/设计令牌.css` 是原型定稿时从这里生成的，之后不再跟着改。
- 页面和零件的样式里不写死颜色、字号、尺寸（宽高、圆角、停的位置，2px 以内的不算）；内外边距、空隙只用间距档。提交前检查（`工具/提交前检查.py`）会拦。确实要例外的（比如来源原色），在那一行写 `样式例外：原因`。
- 改风格 = 改这里的令牌，不逐页去改。
- 令牌区后面是正文：总体原则、骨架、颜色、字、间距、圆角阴影、图标、零件、动效与反馈、布局、交互、规模、状态。数值一律写令牌名或令牌里的数，正文不另定数。

## 令牌区

```yaml
字体:
  font-sans: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Helvetica Neue", sans-serif   # 系统字体
  font-serif: ui-serif, "New York", "Songti SC", "STSong", serif   # 知识库里读的字（全应用只有知识库用宋体，因为它是拿来读的）；编造的 PDF 页里的字
  font-mono: ui-monospace, "SF Mono", Menlo, monospace   # 代码、路径

字号:
  type-micro: 400 11px/14px var(--font-sans)   # 11 小标注：角标、图上的数字
  type-micro-strong: 600 11px/14px var(--font-sans)   # 11 半粗：压在图上的小角标（GIF、张数、时长、实况）
  type-caption: 400 12px/16px var(--font-sans)   # 12 说明：时间、条数、行下面的小字
  type-caption-strong: 600 12px/16px var(--font-sans)   # 12 半粗：浮起来的小胶囊上的字（滚动时浮出的日期、时间轴旁的浮条）
  type-ui: 400 13px/18px var(--font-sans)   # 13 界面：侧栏、菜单、按钮、表单
  type-ui-medium: 500 13px/18px var(--font-sans)   # 13 中粗：表单里每一项的名字、列表里每一条的名字
  type-ui-strong: 600 13px/18px var(--font-sans)   # 13 半粗：分组标题、作者名
  type-body: 400 15px/24px var(--font-sans)   # 15 正文：列表里的推文、摘要，详情正文（列表和详情一样大，点进去字不变大）
  type-body-strong: 600 15px/22px var(--font-sans)   # 15 半粗：列表里的文章标题、卡片标题、详情里的分区小标题（评论区、文字稿，正文色）
  type-body-tight: 400 15px/22px var(--font-sans)   # 15 接着的话：列表一条里、最要紧那句下面的两三行，和它一样的行高
  type-input-big: 400 17px/28px var(--font-sans)   # 17 大字输入行：⌘K 顶上那一行
  type-title-sm: 600 17px/24px var(--font-sans)   # 17 半粗：工具栏标题、弹窗标题
  type-title: 600 20px/28px var(--font-sans)   # 20 半粗：点开以后最上面的标题，全应用只这一种（界面整理第 05 张）
  type-mono: 400 12px/18px var(--font-mono)   # 代码、文件路径
  type-project: 600 14px/20px var(--font-mono)   # GitHub 项目的名字（和 GitHub 上一样用等宽字）
  type-project-title: 600 20px/28px var(--font-mono)   # 点开一个 GitHub 项目，封面底下的名字
  type-project-mid: 600 16px/22px var(--font-mono)   # GitHub 首页：剩得不多、卡片变大时项目的名字
  type-project-hero: 600 28px/36px var(--font-mono)   # GitHub 首页：只剩一个时它的名字
  type-home-find: 500 28px/36px var(--font-sans)   # GitHub 首页那个大输入框里的字
  type-home-count: 500 28px/36px var(--font-mono)   # 大输入框右边的个数
  type-home-find-small: 500 17px/24px var(--font-sans)   # 往下滚、输入框缩成一条贴在工具栏下面时
  type-home-count-small: 500 17px/24px var(--font-mono)   # 同上，个数
  type-num: 500 12px/16px var(--font-mono)   # 分类条上的个数、时间轴下面的年份

文字和图标的颜色:
  c-text: "#1D1D1F"   # 主文字
  c-text-2: "#6E6E73"   # 次要文字：时间、条数、说明（白底上 5.1:1）
  c-text-2-glass: "#636368"   # 窗口里纸上的次要文字：列表、详情、侧栏、设置都用它（纸拉满时米灰纸上选中的那一行也过 4.5:1）；纸往回拉过时再深一档，见「纸透出玻璃」那一组
  c-text-soft: rgba(0, 0, 0, .62)   # 列表一条里接着的话：比最要紧那句退半步，比时间、名字近一步（白底上 6.1:1）
  c-warn-text: "#944E00"   # 要留意的那几个字（未连接、恢复演练未通过）：比次要文字还深一点，哪种纸上都过 4.5:1
  c-text-3: "#AEAEB2"   # 最淡：只给占位字、禁用
  c-icon: "#86868B"   # 图标灰（选中、悬停时换成主文字色）
  c-on-accent: "#FFFFFF"   # 强调色上的字

强调色和状态色:
  c-accent: "#0087FF"   # 强调色：正式版跟系统设置走，原型默认用 #0087FF（比系统蓝亮一点，2026-10-22 定）
  c-accent-press: "#0071D6"   # 按下时（强调色按原来的比例加深）
  c-accent-soft: rgba(0, 135, 255, .12)   # 选字的底、框选
  c-now: color-mix(in srgb, var(--c-accent) 8%, transparent)   # 文字稿里正在说的那一句的底（跟着放到哪亮，2026-12-17 用户在小样里选「浅蓝底」），跟着强调色变
  c-focus: rgba(0, 135, 255, .5)   # 用键盘挪到的按钮、开关、分段切换外面那一圈（跟着强调色变）；输入框聚焦不用它，见「输入框三种」
  c-danger: "#FF3B30"   # 危险：失败的点、删除
  c-danger-text: "#BC0012"   # 红字：纸拉满时每种纸上，压在设置的分组块、淡红底的按钮、停上去那层灰上，也都过 4.5:1
  c-danger-soft: rgba(255, 59, 48, .1)   # 危险按钮的淡红底
  c-success: "#34C759"   # 完成
  c-warning: "#FF9F0A"   # 提醒
  c-star: "#FFB000"   # 标星
  c-mark: rgba(255, 204, 0, .4)   # 搜索命中的字底下垫的黄

面和填充:
  c-block: "#FFFFFF"   # 白块：列表
  c-group: rgba(0, 0, 0, .035)   # 设置的分组块：玻璃内容板上只比底稍深一点（照 Craft），没有边框和阴影
  c-lost-page: rgba(0, 0, 0, .02)   # 公众号原版里图片丢了时替换图的底：比文章的底稍灰一点（白底上是 #FAFAFA，照用户选的小样），半透明，文章底色不是白的也跟着
  c-fill: rgba(118, 118, 128, .1)   # 浅灰填充：次要按钮、白块上的输入框、标签胶囊
  c-fill-press: rgba(118, 118, 128, .18)   # 浅灰填充按下时
  c-store-items: var(--c-accent)   # 设置里「已用空间」分段条：收藏（最深的蓝，照新原型）；「统计」的占用空间：视频
  c-store-database: color-mix(in srgb, var(--c-accent) 60%, var(--c-block))   # 分段条：数据库（浅一档的蓝）；「统计」：图片
  c-store-cache: color-mix(in srgb, var(--c-accent) 32%, var(--c-block))   # 分段条：缓存（再浅一档的蓝）；「统计」：正文
  c-store-models: var(--c-text-3)   # 分段条：本地模型和运行环境（灰）
  c-store-index: color-mix(in srgb, var(--c-text-3) 60%, var(--c-block))   # 「统计」的分段条：语义搜索索引（浅一档的灰；蓝的是你存的，灰的是 himind 自己用的）
  c-store-other: var(--c-fill-press)   # 分段条：其他（最浅的灰）；「统计」：数据库和其他
  c-hover: rgba(0, 0, 0, .035)   # 悬停：比选中再浅一档
  c-select: rgba(0, 0, 0, .065)   # 选中（焦点在这一栏时）
  c-select-quiet: rgba(0, 0, 0, .045)   # 选中（焦点在别的栏时）
  c-row-hover: rgba(0, 0, 0, .025)   # 通栏直角的行（推文、文章、文件的列表）悬停：铺满整栏的面积大，比圆角块浅
  c-row-select: rgba(0, 0, 0, .05)   # 通栏的行选中（焦点在这一栏时）
  c-row-select-quiet: rgba(0, 0, 0, .038)   # 通栏的行选中（焦点在别的栏时）
  c-press: rgba(0, 0, 0, .09)   # 按住不放时
  c-hairline: rgba(0, 0, 0, .08)   # 分隔线
  c-hairline-strong: rgba(0, 0, 0, .14)   # 输入框聚焦时的细边
  c-scrim: rgba(20, 20, 22, .42)   # 压在图片上的深色半透明底（张数、时长）
  c-scrim-hover: rgba(20, 20, 22, .62)   # 压在图片上的深色半透明圆按钮（视频正中的播放按钮、右下角的「⋯」）指着、菜单开着时；带字的按钮（封面上的「更换封面」）平时就用它，压在白底的图上字也看得清
  c-on-scrim: "#FFFFFF"   # 深色半透明底上的字
  c-dot-on-image: rgba(255, 255, 255, .55)   # 压在图上的翻页点（图文详情左右排时），没轮到的；轮到的是 c-on-scrim
  c-backdrop: rgba(0, 0, 0, .18)   # 确认框、弹出窗口背后压暗
  c-drop-veil: color-mix(in srgb, var(--c-block) 72%, transparent)   # 拖着文件进窗口时整个窗口蒙的一层浅色
  c-drop-card: color-mix(in srgb, var(--c-accent) 6%, var(--c-block))   # 蒙层中间那张卡片的底（一点点蓝）
  c-drop-edge: color-mix(in srgb, var(--c-accent) 55%, transparent)   # 那张卡片的虚线边
  c-lilac: "#A07CE0"   # 淡紫：「要不要找一找」那张卡片（光晕卡片）右下角那团光、左边圆里蓝到紫的另一头（取自 wallpaper-blue 的紫）
  c-find-glow-blue: radial-gradient(70% 140% at 0% 0%, color-mix(in srgb, var(--c-accent) 11%, transparent), transparent 70%)   # 光晕卡片左上角那团淡蓝
  c-find-glow-lilac: radial-gradient(60% 140% at 100% 100%, color-mix(in srgb, var(--c-lilac) 13%, transparent), transparent 70%)   # 右下角那团淡紫
  c-find-badge: linear-gradient(135deg, var(--c-accent), var(--c-lilac))   # 光晕卡片左边圆的底：蓝到紫
  c-progress-moving: linear-gradient(90deg, transparent, color-mix(in srgb, var(--c-accent) 38%, transparent), transparent)   # 进度条还在做时（翻译），槽里走过的那道光
  c-tag-edge: rgba(0, 0, 0, .28)   # 还没定的胶囊（「可能是 …」）那一圈虚线
  c-viewer: rgba(12, 12, 14, .86)   # 看大图、看视频时铺满窗口的深色底
  c-on-viewer-fill: rgba(255, 255, 255, .14)   # 深色底上的圆按钮
  c-player: "#000000"   # 视频放起来以后画面外面（竖屏两边）的底
  c-player-bar: rgba(32, 32, 34, .76)   # 视频控制栏、视频上浮起来的菜单和音量条：同一种深色玻璃（菜单会伸到画面外的白底上，再透白字就看不清了）；封面上的「更换封面」指着、面板开着时
  c-player-fill: rgba(255, 255, 255, .1)   # 深色菜单里小胶囊的底、开着下一级的那一项
  c-player-track: rgba(255, 255, 255, .26)   # 控制栏里进度、音量的轨道，缓冲好的那一段再叠一层
  c-player-dim: rgba(255, 255, 255, .72)   # 控制栏里次要的字（总时长）
  c-on-viewer-fill-press: rgba(255, 255, 255, .26)   # 深色底上的圆按钮，悬停
  c-on-viewer-2: rgba(255, 255, 255, .8)   # 深色底上的次要字（第几张）
  c-code-bg: "#1C1C1E"   # 代码块的深底
  c-code-text: "#E5E5EA"   # 代码块里的字

悬停说明:
  c-bar: "rgba(118, 118, 128, .46)"   # GitHub 首页时间轴的柱子：一排摆开面积大，比图标灰轻
  c-tip-bg: "#3D4146"   # 深灰小条
  c-tip-edge: "#2E3134"   # 小条的描边
  c-tip-text: "#E1E2E3"   # 小条上的字（照 Craft 前台量的，2026-11-26；原来 #EEEFF0，亮了一档）
  c-tip-key: rgba(225, 226, 227, .55)   # 快捷键（更淡）：上面那个字色再淡到 55%

头像底色:
  tone-0: linear-gradient(#A7AEBA, #858C99)   # 没有照片的单字头像，六种低饱和底色轮着用
  tone-1: linear-gradient(#A9B6A6, #869483)
  tone-2: linear-gradient(#BFAE9C, #9C8B79)
  tone-3: linear-gradient(#B3A6BD, #8F829B)
  tone-4: linear-gradient(#9FB3BE, #7C909C)
  tone-5: linear-gradient(#BCA4A8, #997F84)

窗口按钮:
  c-traffic-close: "#FF5F57"   # 原型里画的红黄绿（正式版是系统的）
  c-traffic-min: "#FEBC2E"
  c-traffic-zoom: "#28C840"

来源原色:
  c-x-blue: "#1D9BF0"   # 只用在推文内容里：链接、话题
  c-x-blue-press: "#1A8CD8"   # 推文里写成一段字的按钮（翻译、转文字）按下时
  c-x-line: "#CFD9DE"   # 推文串的连线
  c-xhs-red: "#FF2442"   # 小红书翻页点
  c-ig-blue: "#0095F6"   # Instagram 翻页点
  c-wechat-green: "#07C160"   # 小绿书翻页点（微信绿）
  c-douyin-red: "#FE2C55"   # 抖音图文作品的翻页点（抖音自己的红）
  c-bili-blue: "#00AEEC"    # 哔哩哔哩动态、专栏的翻页点（哔哩哔哩自己的蓝）
  c-reddit-orange: "#FF4500"   # Reddit 几张图的帖子的翻页点（Reddit 自己的橙）
  c-reddit-line: rgba(0, 0, 0, .1)   # Reddit 评论一层层往里缩时，从上一条头像下面拉下来的那条细竖线（照 Reddit这条线第 01 张的小样）

安装引导示意图 → guideIllustration.css:   # 安装插件的引导（plugin-guide 的 PluginScene）画的 Mac 桌面：Chrome 和访达用它们自己的颜色，一眼看得出是图、不是能点的界面；himind 自己的东西（强调色、红绿灯、纸）照旧用别的组。只这一处用，单独成一张颜色卡，不进 tokens.css
  ill-chrome-frame: "#DDE3EA"   # Chrome 的标签条
  ill-chrome-blue: "#0B57D0"   # Chrome 的蓝：打开的开关、按钮上的字、拖放的虚线框
  ill-chrome-field: "#EDF1F5"   # Chrome 的地址栏、搜索框
  ill-chrome-page: "#F3F6F9"   # 扩展程序页的底
  ill-ink: "#1F1F1F"   # 画里的字
  ill-ink-2: "#5F6368"   # 画里的次要字、线条图标
  ill-ink-3: "#9AA0A6"   # 画里更淡的字、点不了的箭头
  ill-hairline: rgba(0, 0, 0, .09)   # 画里的分隔线、卡片的边
  ill-edge: rgba(0, 0, 0, .12)   # Chrome 窗口外沿那一圈
  ill-edge-finder: rgba(0, 0, 0, .1)   # 访达窗口外沿那一圈
  ill-bar: rgba(0, 0, 0, .2)   # 别的扩展程序卡片上代替字的条：名字
  ill-bar-2: rgba(0, 0, 0, .1)   # 代替字的条：版本、侧栏的项
  ill-bar-3: rgba(0, 0, 0, .065)   # 代替字的条：说明
  ill-off: "#C9CED6"   # 关着的开关
  ill-knob-shadow: drop-shadow(0 1px 1px rgba(0, 0, 0, .25))   # 开关圆钮下的影
  ill-avatar: "#C7D7F5"   # 地址栏右边的头像
  ill-menubar: rgba(255, 255, 255, .55)   # 屏幕顶上的菜单栏
  ill-sidebar: "#EEF1F5"   # 访达的侧栏
  ill-side-icon: rgba(0, 135, 255, .35)   # 访达侧栏的小图标
  ill-select: rgba(0, 0, 0, .07)   # 访达里选中的那一格
  ill-folder-back: "#4AA3EC"   # 文件夹的后片
  ill-folder-top: "#A6D8FC"   # 文件夹前片渐变的上端
  ill-folder-bottom: "#73BAF5"   # 文件夹前片渐变的下端
  ill-veil: rgba(255, 255, 255, .9)   # 拖到扩展程序页上时盖住整页的那层
  ill-tone-0: "#E9B7A9"   # 别的扩展程序的图标（只画色块）
  ill-tone-1: "#ADD2BB"
  ill-tone-2: "#EFD18F"
  ill-tone-3: "#BDB8EC"
  ill-tone-4: "#A9CBE3"
  ill-brand: "#0A84F5"   # 「himind 保存一切」卡片上的插件图标（照插件图标「一叠纸」画）：底
  ill-brand-back: "#E3EAF3"   # 插件图标：后面两张纸
  ill-brand-sheet: "#FFFFFF"   # 插件图标：最上面那张纸
  ill-brand-line: "#B5BCC6"   # 插件图标：纸上的一行字
  ill-brand-pic: "#BFD8F2"   # 插件图标：纸上的图
  ill-brand-ribbon: "#0087FF"   # 插件图标：书签条
  ill-cursor: "#000000"   # 鼠标箭头
  ill-cursor-edge: "#FFFFFF"   # 鼠标箭头的白边

提示词页 → promptPage.css:   # 「提示词」那一页（prompt-page 模块）的字和尺寸；2026-12-28 用户点头的样子。只这一页用，不进 tokens.css
  type-prompt-words: 400 13px/20px var(--font-sans)   # 画面背后露出来的提示词
  type-prompt-paper-1: 400 15px/23px var(--font-sans)   # 没有配图的那张纸：写得下就用大一号，一共五号，最小的是上面那行
  type-prompt-paper-2: 400 17px/26px var(--font-sans)
  type-prompt-paper-3: 400 20px/30px var(--font-sans)
  type-prompt-paper-4: 400 24px/35px var(--font-sans)
  c-prompt-back: rgba(15, 15, 55, .05)   # 画面背后那张纸、墙分开以后露出来的底：半透明，换了纸跟着纸走（白纸上是 #F3F3F5）
  c-prompt-sweep: color-mix(in srgb, var(--c-accent) 20%, transparent)   # 复制的时候字上扫过的那一道
  c-prompt-slot-hover: color-mix(in srgb, var(--c-accent) 18%, transparent)   # 留给人换的那几处指着的时候（平时是 c-accent-soft）
  c-prompt-blank: rgba(0, 0, 0, .015)   # 一条都没有时，空画框里面
  prompt-dim: .32   # 展开着一条时，墙上别的退到这么淡
  prompt-gap: 8px   # 图和图之间，四面一样
  prompt-head: 44px   # 一组的标题连它下面的空
  prompt-between: 64px   # 上一组最后一排到下一组的标题
  prompt-foot: 44px   # 画面抬起来，露出的名字那一行
  prompt-bar: 3px   # 一条里有几张图时，指着它底下那几截短杠多高
  sh-prompt-bar: 0 0 2px rgba(0, 0, 0, .25)   # 短杠的影子：压在白图上也看得见
  prompt-pad: 32px   # 展开的那块，上下各留
  prompt-thumb: 52px   # 一条里有几张图时，大图底下的一颗小图
  sh-prompt-now: inset 0 0 0 2px var(--c-text)   # 正看着的那颗小图，里面一圈
  sh-prompt-fill: 0 0 0 1.5px var(--c-accent)   # 正在改的那一处，外面一圈
  prompt-ref: 34px   # 参考图那一小张，和它旁边的按钮一样高
  prompt-ref-big: 440px   # 指着参考图浮出来的那张，最宽、最高
  prompt-act: 34px   # 「复制提示词」那一排按钮
  prompt-lift: 28px   # 换到另一类时，新的一面从旁边这么远淡进来
  prompt-find-w: 220px   # 工具栏的搜索框
  prompt-find-w-on: 320px   # 点进去打字的时候
  prompt-find-min: 96px   # 窗口很窄时最窄缩到这
  prompt-blank-h: 640px   # 一条都没有时，空着的墙露这么高，往下淡掉
  type-prompt-card: 600 17px/26px var(--font-sans)   # 视频、前端那两类：连封面都没有的，格子里写的那句
  c-prompt-rule: rgba(15, 15, 55, .16)   # 格子底下那条分段的细线，还没放到的
  prompt-cell-w: 330px   # 一格差不多这么宽：一行几格照它分
  prompt-film-foot: 56px   # 画面下面：细线、名字、几秒几句
  prompt-film-row: 28px   # 一排和一排之间
  prompt-film-rule: 3px   # 那条细线多粗
  prompt-film-out: .6   # 展开着的那一格，留在原处淡到这么淡
  prompt-step: 56px   # 一套点开以后，最上面那排步骤多高
  sh-prompt-line: 0 0 0 .5px rgba(0, 0, 0, .35), 0 0 6px rgba(0, 0, 0, .35)   # 指着哪一刻、放到哪的那条白线：压在白的画面上也看得见
  prompt-track-min: 56px   # 展开以后画面底下那条胶片：最矮
  prompt-track-max: 144px   # 最高
  prompt-track-dim: .45   # 还没放到、放过了的几段
  prompt-play: 44px   # 播放、几分几秒、声音那一行
  type-prompt-note: 400 14px/23px var(--font-sans)   # 文字那一类：一格格里露着的原文
  prompt-note-top: 42px   # 一格里原文上面一共多高：细线、题目那一行
  prompt-note-gap: 40px   # 一列和一列之间
  prompt-note-row: 24px   # 一排和一排之间；展开的那块上下也各隔这么多
  prompt-note-copy: 78px   # 指着一格出来的「复制」多宽：照「已复制」定死
  prompt-note-dim: .42   # 展开着一条时，别的格子退到这么淡
  type-prompt-read: 400 16px/28px var(--font-sans)   # 展开以后的全文
  type-prompt-code: 400 13px/22px var(--font-mono)   # 全文是代码、JSON 时
  prompt-read-side: 300px   # 展开以后左边题目、按钮那一栏
  prompt-read-gap: 56px   # 两栏之间
  prompt-read-w: 760px   # 右边全文最宽
  prompt-swap-w: 640px   # 「更换图片」的小面板：图那一块最宽
  prompt-swap-h: 540px   # 最高，再多就在里面滚
  prompt-swap-least: 120px   # 一排图最矮：再矮就认不出是哪张了
  prompt-swap-most: 200px   # 一排图最高：图少的时候
  prompt-swap-rest: 60px   # 图上面、下面的字一共多高：窗口矮的时候要给它留着
  prompt-swap-zoom: 1.05   # 指着的那一格，图在框里放大到多大

报告页 → reportPage.css:   # 助手写的报告（report 模块）：正文、凭哪几条写的那一栏、写过的都列在一起的那一页；2026-12-30 用户点头的样子
  type-report-lead: 400 17px/29px var(--font-sans)   # 开头先答的那一段
  type-report-cell: 400 13px/20px var(--font-sans)   # 表格里的字、小卡里的原话
  type-report-step: 500 13px/24px var(--font-sans)   # 一步步前面的灰数字
  type-report-n: 500 12px/16px var(--font-sans)   # 右边那一栏每条前面的号
  type-report-repo: 600 13px/18px var(--font-mono)   # 右边那一栏里 GitHub 项目的名字
  report-part: 40px   # 小标题上面空多少
  report-step: 26px   # 一步步的字往里缩多少
  report-label: 72px   # 表格最左边那一列
  report-label-long: 112px   # 那一列里有长名字时
  report-cell: 116px   # 表格别的列最窄；列太多放不下就左右滚
  report-pic-h: 420px   # 图最高
  report-play: 26px   # 视频右下角那颗播放
  report-dot: 6px   # 正在写的时候，还没核对的出处
  report-bone: 14px   # 还没写出字时那几条灰的多高
  report-peek-w: 320px   # 指着小数字出来的小卡
  report-n-w: 16px   # 右边那一栏每条前面的号占多宽
  report-face: 28px   # 右边那一栏每条的头像
  report-row: 60px   # 右边那一栏一条最矮
  report-thumb-w: 72px   # 右边那一栏每条的小图
  report-thumb-h: 44px
  report-thumb-r: 7px
  report-rise: 8px   # 新写好的一块从下面这么远升上来
  report-foot: 168px   # 正文滚到底，最后一行离窗口底边至少这么多：底下的框展开两三行也盖不着

改动页 → editPage.css:   # 助手改过的一批（edits 模块）：归过类的四格、点名改的、右边每类几条；2026-12-30 用户点头的样子
  type-edit-shot: 400 13px/20px var(--font-sans)   # 新建的那面图墙里，没有图的一格写的字
  type-edit-big: 600 28px/36px var(--font-sans)   # 尚未归类原来几条、还剩几条
  c-edit-new: "#0063BD"   # 刚放进去的分类：浅蓝底上的字
  c-edit-was: rgba(118, 118, 128, .26)   # 每类几条：原来就有的那一截
  edit-off: .45   # 撤了的一处淡到这么淡
  edit-face: 22px   # 每条的头像、每组的图标占多宽
  edit-row: 38px   # 归好的：一条多高
  edit-line: 60px   # 放错的、拿不准的：一条最矮
  edit-who: 104px   # 一条后面写是谁的，最宽
  edit-badge: 40px   # 新建的分类前面那个图标块
  edit-bone: 14px   # 还没归出来时那几条灰的多高
  edit-bar-row: 36px   # 每类几条：一类一行
  edit-bar: 8px   # 那一条多粗
  edit-bar-r: 2px   # 那一条的圆角
  edit-bar-n: 84px   # 后面「34 → 55」占多宽
  edit-num: 16px   # 「55」占多宽：两位数一样齐
  edit-check: 78px   # 每日检查：一条最矮，三行字
  edit-check-face: 28px   # 每日检查：每条前面的头像、图标
  edit-check-acts: 104px   # 每日检查：后面那两颗按钮占多宽，换成别的按钮时也这么宽
  edit-check-line: 20px   # 每日检查：改了几个字的那一句，折行时一行多高

登录按钮:
  c-chatgpt: "#000000"   # 「用 ChatGPT 登录」按钮的底：OpenAI 的规定是黑底白字、带 ChatGPT 标识（https://developers.openai.com/siwc/website）
  c-on-chatgpt: "#FFFFFF"   # 它上面的字和标识
  c-chatgpt-hover: "#2B2B2B"   # 它悬停时（黑底上盖灰看不出来，直接换一档）
  c-chatgpt-press: "#3D3D3D"   # 它按下时

知识库（树和书页；2026-12-23 用户点头的样子）:
  c-kb-ink: "#26332B"   # 老线、老叶的墨绿
  c-kb-leaf-1: "#56745F"   # 叶子四档，从老到新
  c-kb-leaf-2: "#6C9367"
  c-kb-leaf-3: "#84B255"
  c-kb-leaf-4: "#97D046"   # 最近更新的
  c-kb-silk-1: "#527253"   # 根和枝的线：老的用墨绿（c-kb-ink），往新一档一档亮
  c-kb-silk-2: "#74AB3C"
  c-kb-silk-3: "#7FBD2E"   # 最近更新的
  c-kb-green-text: "#3D7514"   # 最近更新的写成字（白底上 5.6:1）
  c-kb-red: "#B23A24"   # 有争议、有误、还缺的：要当心的
  c-kb-line: rgba(38, 51, 43, .16)   # 书页里的分隔线
  c-kb-mark: rgba(151, 205, 70, .24)   # 主题页里点中的那一句垫的底；这一条和引用块、首字的底都是半透明的，白纸上是 #E6F3D3，换了纸跟着纸走
  c-kb-mark-ok: "#7D9A83"   # 说法标记的叶子：已证实（淡一些，不抢正文）
  c-kb-mark-weak: "#4A5A50"   # 说法标记的叶子：单一来源、观点
  c-kb-quote: "#45504A"   # 依据里的原话、补列的说法
  c-kb-tpl: rgba(165, 185, 155, .1)   # 正文里引用块的底（白纸上 #F6F8F5）
  c-kb-words: "#4D584F"   # 提示词卡片没有图时的原文
  c-kb-say: "#5C665F"   # 卡片和格子里题目下面那一句
  c-kb-shade: rgba(20, 28, 22, .5)   # 提示词卡片配图底下那一层暗，白线才看得见
  c-kb-face: rgba(115, 162, 75, .15)   # 工具那一格首字的底（白纸上 #EAF1E4）
  c-kb-face-ink: "#3D5A45"   # 工具那一格的首字
  type-kb-h1: 900 40px/54px var(--font-serif)   # 主题页的题目
  type-kb-gist: 400 21px/36px var(--font-serif)   # 题目下面那一段总结
  type-kb-body: 400 18px/34px var(--font-serif)   # 主题页正文
  type-kb-h2: 900 21px/32px var(--font-serif)   # 正文里的小节题
  type-kb-item: 900 19px/27px var(--font-serif)   # 分支页一行的题目
  type-kb-peek: 400 14px/23px var(--font-serif)   # 停上去那张小卡、收藏底下小面板里的话
  type-kb-group: 900 18px/24px var(--font-serif)   # 分支页每组上头那个名字
  type-kb-limb: 900 56px/62px var(--font-serif)   # 分支页左边竖写的名字
  # 主题页三档：内容区 1400 起用上面那几个；不到 1400 用 -mid；不到 1140、两栏、一栏时题目用 -tight
  type-kb-h1-mid: 900 34px/46px var(--font-serif)
  type-kb-h1-tight: 900 30px/42px var(--font-serif)
  type-kb-gist-mid: 400 19px/33px var(--font-serif)
  type-kb-body-mid: 400 17px/32px var(--font-serif)
  type-kb-entry: 900 16px/25px var(--font-serif)   # 依据里条目的标题
  type-kb-entry-mid: 900 15px/23px var(--font-serif)
  type-kb-quote: 400 17px/27px var(--font-serif)   # 依据里的原话
  type-kb-quote-mid: 400 15px/24px var(--font-serif)
  type-kb-wrong: 400 18px/30px var(--font-serif)   # 有误那一句、待补充的问题
  type-kb-link: 900 18px/30px var(--font-serif)   # 相关主题的名字
  type-kb-more: 400 15px/25px var(--font-serif)   # 正文后面补列的说法
  type-kb-raw: 400 16px/28px var(--font-serif)   # 还没写成正文时相关收藏那一句
  type-kb-ring: 400 16px/26px var(--font-serif)   # 更新记录
  type-kb-date: 400 13px/26px var(--font-sans)   # 更新记录的日期
  type-kb-note: 400 14px/23px var(--font-sans)   # 有误的缘由、待补充和相关主题的说明
  type-kb-tpl: 400 15px/27px var(--font-sans)   # 引用块里的字
  type-kb-side: 400 13px/21px var(--font-sans)   # 依据那一栏
  type-kb-tally: 400 13px/20px var(--font-sans)   # 题目下面那排叶子底下的字
  type-kb-many: 500 10.5px/1 var(--font-sans)   # 句末叶子旁边那个小数：几条收藏都说到
  # 知识库的五种列表和条目页
  type-kb-shelf: 900 28px/34px var(--font-serif)   # 列表里一组的名字（竖着写在左边）
  type-kb-card: 900 18px/27px var(--font-serif)   # 提示词卡片的题目
  type-kb-card-say: 400 14px/22px var(--font-sans)   # 卡片题目下面那一句
  type-kb-card-words: 400 13px/21px var(--font-sans)   # 没有图的卡片上的原文
  type-kb-face: 900 19px/1 var(--font-serif)   # 工具那一格左边的首字
  type-kb-face-big: 900 34px/1 var(--font-serif)   # 工具条目页那一格的首字
  type-kb-face-mid: 900 28px/1 var(--font-serif)
  type-kb-tool: 600 15px/21px var(--font-sans)   # 工具那一格的名字
  type-kb-op: 900 26px/40px var(--font-serif)   # 写作方法的第一句
  type-kb-op-tight: 900 23px/36px var(--font-serif)   # 内容区不到 1140 时写作方法的第一句
  type-kb-pick: 900 32px/46px var(--font-serif)   # 选题的题目
  type-kb-pick-mid: 900 28px/40px var(--font-serif)
  type-kb-pick-say: 400 17px/30px var(--font-serif)   # 选题题目下面的角度
  type-kb-say: 400 17px/28px var(--font-serif)   # 查阅那种列表里的每一句
  type-kb-say-mid: 400 16px/27px var(--font-serif)
  type-kb-leaf: 900 15px/22px var(--font-serif)   # 查阅那种列表右边、收藏底下小面板里的主题名字
  type-kb-leaf-mid: 900 14px/21px var(--font-serif)
  type-kb-said: 900 34px/50px var(--font-serif)      # 写作方法条目页的第一句
  type-kb-said-mid: 900 29px/43px var(--font-serif)
  type-kb-said-tight: 900 25px/38px var(--font-serif)
  type-kb-pt: 400 20px/34px var(--font-serif)        # 查阅那种条目页一句一句
  type-kb-pt-mid: 400 18px/31px var(--font-serif)
  type-kb-orig-mid: 400 14px/24px var(--font-serif)  # 那一句下面的原话（内容区不宽时）
  type-kb-excerpt: 400 13px/21px var(--font-serif)   # 条目页左边来源下面的几行原文
  type-kb-top: 900 17px/25px var(--font-serif)       # 查阅那种条目页右边的主题名
  type-kb-full: 400 15px/26px var(--font-sans)       # 能整段复制的全文
  type-kb-num: 900 30px/40px var(--font-serif)       # 条目页右边看、存那两个大数
  type-kb-num-mid: 900 25px/34px var(--font-serif)   # 内容区不到 1400 时看、存那两个数
  type-kb-code: 400 14px/1 var(--font-mono)   # 正文里的代码
  type-kb-pre: 400 13px/1.7 var(--font-mono)   # 正文里的代码块

玻璃:
  wallpaper: radial-gradient(90% 70% at 8% 0%, #C9D9F6 0%, rgba(201, 217, 246, 0) 70%), radial-gradient(80% 60% at 92% 12%, #DCD3F3 0%, rgba(220, 211, 243, 0) 70%), radial-gradient(90% 60% at 30% 62%, #F6D6E2 0%, rgba(246, 214, 226, 0) 70%), radial-gradient(100% 60% at 70% 105%, #D2EDCF 0%, rgba(210, 237, 207, 0) 72%), #E6E6EE   # 原型用的桌面（正式版是真桌面）
  wallpaper-blue: radial-gradient(90% 80% at 10% 0%, #6E8FE8 0%, rgba(110, 143, 232, 0) 70%), radial-gradient(80% 70% at 95% 30%, #A07CE0 0%, rgba(160, 124, 224, 0) 70%), radial-gradient(100% 70% at 40% 110%, #3B5BC4 0%, rgba(59, 91, 196, 0) 70%), #5C6FC9   # 对照用的桌面：蓝紫
  wallpaper-warm: radial-gradient(90% 80% at 0% 0%, #F7C59F 0%, rgba(247, 197, 159, 0) 70%), radial-gradient(80% 70% at 100% 20%, #F29E9E 0%, rgba(242, 158, 158, 0) 70%), radial-gradient(100% 70% at 50% 110%, #E9D8A6 0%, rgba(233, 216, 166, 0) 72%), #EFC9B0   # 对照用的桌面：暖橙
  wallpaper-dark: radial-gradient(90% 80% at 15% 10%, #2E3A55 0%, rgba(46, 58, 85, 0) 70%), radial-gradient(80% 70% at 90% 80%, #3A2E4A 0%, rgba(58, 46, 74, 0) 70%), #1B1D24   # 对照用的桌面：深色
  glass-sample: "#F0F0F3"   # 设计规范页里垫在「玻璃上的零件」底下的那块浅灰：看得出白胶囊、白搜索框靠影子浮起来
  glass-base: rgba(240, 240, 243, .66)   # 底板：整个窗口，透出约三成桌面
  glass-side: rgba(244, 244, 246, .8)   # 侧栏：实一点
  glass-content: rgba(248, 248, 250, .52)   # 内容板：透一点
  glass-float: rgba(250, 250, 251, .82)   # 浮起来的东西（菜单、提示条、浮条）
  glass-ask: rgba(252, 252, 253, .9)   # 底下的框：一直浮在正文上面，比菜单实一点
  ask-glow: "#A07CE0"   # 助手在答时绕着框走的那道光：从强调色过渡到它
  glass-blur: saturate(180%) blur(24px)   # 浮起来的玻璃把后面糊掉
  player-blur: saturate(150%) blur(28px)   # 视频上的深色玻璃把画面糊掉（比浅玻璃少提一点饱和，控制栏不发绿发红）
  bar-mix: 60%   # 工具栏那一条的毛玻璃：底下那块（白块、纸）的颜色留多少，其余透出滚过去的内容（照 Craft）
  bar-mix-flush: 94%   # 通栏列表顶上那一条留多少：图多字多的列表滚过去时几乎不透，下面一条细线收住，不淡出
  bar-blur: saturate(180%) blur(8px)   # 工具栏毛玻璃糊得轻：滚过去的字糊成一团团、还看得出是字；糊到 20 以上字就整个化没了
  banner-blur: blur(36px) saturate(1.3)   # 作者页横幅：没有头图，把头像放大再糊成一片颜色（每个作者都不一样）
  scrim-blur: blur(10px)   # 压在图上的深色小角标把底下那一小块图糊一点，字在花图上也看得清
  drop-blur: blur(6px)   # 拖文件进窗口的蒙层把后面轻轻糊一下
  glass-edge: inset 0 .5px 0 rgba(255, 255, 255, .75), inset 0 0 0 .5px rgba(255, 255, 255, .28), 0 0 0 .5px rgba(0, 0, 0, .06)   # 玻璃板的亮边和细描边
  paper-mi: "#F4F4EC"   # 纸色（整扇窗口共用一张纸）：米灰（新原型的默认）
  paper-white: "#FFFFFF"   # 纸色：白（正式版的默认，2026-11-10 用户定）
  paper-blue-top: "#EEF5F9"   # 纸色：淡蓝顶上的颜色，往下淡成白（paper-white）。不能再蓝：再蓝，选中的那一行、纸最透时灰字就不到 4.5:1
  paper-blue-stop: 72%   # 淡蓝淡成白停在从上往下多远，再往下是白
  paper-veil: none   # 吸顶的条（推文的回复栏、视频停在顶上的播放区、作者目录的筛选框和字母）把滚到它底下的内容糊成什么样：纸不透时不用糊，纸透出玻璃时见「纸透出玻璃」那一组

窗口在后台 @ .win[data-inactive]:
  glass-base: "#EDEDEF"   # 窗口不在前台：玻璃都变平、不透
  glass-side: "#E6E6E9"
  glass-content: "#F2F2F4"
  glass-edge: 0 0 0 .5px rgba(0, 0, 0, .06)

纸透出玻璃 @ .win[data-paper-see]:
  c-text-2-glass: "#555559"   # 纸往回拉过时（设置「外观」）纸上的次要小字再深一档：纸最透（75%）、窗口后面是黑的、字又在选中的那一行上也过 4.5:1（再深就和正文的黑分不开）
  c-text-soft: rgba(0, 0, 0, .7)   # 列表里接着的话跟着再深一档
  c-warn-text: "#7A3F00"   # 纸往回拉过时要留意的那几个字跟着再深一档
  c-danger-text: "#A00010"   # 红字也跟着再深一档：每种纸最透、窗口后面是黑的，压在分组块、淡红底、停上去那层灰上也过 4.5:1
  c-kb-green-text: "#336211"   # 知识库里的绿字、红字、题目下面那一句跟着再深一档：每种纸最透、窗口后面是黑的，字又压在淡底上、停上去那层灰上，也过 4.5:1
  c-kb-red: "#9C331F"
  c-kb-say: "#505A53"
  c-text-2: var(--c-text-2-glass)   # 用 c-text-2 的零件落在纸上时，也换成这一档
  paper-veil: saturate(180%) blur(24px)   # 纸透出玻璃时，吸顶的条把滚到底下的内容糊到看不出字（糊到 20 以上字就化没了）；盖在列表上的详情不糊，滑完把底下的列表藏起来

设置页的字 @ .settings:
  type-ui: 400 14px/20px var(--font-sans)   # 设置页右边内容区里的字大一号（侧栏不变）：外接的 1 倍屏上 13 号、12 号太小（2026-11-26 用户定）；行高 48、68 放得下
  type-ui-strong: 600 15px/22px var(--font-sans)   # 组标题：三档里最大的一档
  type-ui-medium: 500 14px/20px var(--font-sans)   # 每一行的名字：加粗，一眼先扫到它
  type-caption: 400 13px/18px var(--font-sans)   # 组说明、行下面的说明
  type-caption-strong: 600 13px/18px var(--font-sans)

间距:
  sp-2: 2px   # 只在零件内部微调
  sp-4: 4px
  sp-6: 6px   # 只在零件内部微调
  sp-8: 8px
  sp-12: 12px
  sp-16: 16px
  sp-20: 20px
  sp-24: 24px
  sp-32: 32px
  sp-48: 48px

圆角:
  r-xs: 4px   # 很小的东西：键帽、勾选框
  r-key: 6px   # 设置「快捷键」里的一颗键（比键帽大）
  r-now: 6px   # 文字稿里正在说的那一句垫的浅蓝底（用户选的小样 A）
  r-row: 8px   # 行、菜单项、选中块
  r-float: 12px   # 菜单、弹出层、提示条、图片
  r-side: 10px   # 侧栏里的灰块：行、任务那一块（= r-panel − sb-pad，和侧栏同心）
  r-panel: 18px   # 玻璃板：侧栏（= r-win − win-inset，和窗口同心）
  r-block: 16px   # 白块：列表、设置
  r-group: 18px   # 设置的分组块
  r-ask: 24px   # 底下的框开着时（收着是两头圆的）
  r-win: 26px   # 窗口的外圆角：系统画的（macOS 26 带 unified 工具栏的窗口），这里只记下来给里面的照着算
  r-full: 999px   # 按钮、胶囊
  r-avatar-icon: 28%   # 没有作者的头像：方一点的图标块（和人的圆头像分开）

阴影:
  sh-control: 0 0 0 .5px rgba(0, 0, 0, .05), 0 1px 2px rgba(0, 0, 0, .07), 0 2px 8px rgba(0, 0, 0, .04)   # 玻璃上的白按钮：很轻、贴身
  sh-block: 0 0 0 .5px rgba(0, 0, 0, .05), 0 1px 2px rgba(0, 0, 0, .03), 0 6px 20px rgba(0, 0, 0, .05)   # 白块
  sh-find: inset 0 0 0 .5px color-mix(in srgb, var(--c-accent) 22%, transparent), var(--sh-block)   # 光晕卡片：一圈淡蓝细边，影子和白块一样
  sh-float: 0 0 0 .5px rgba(0, 0, 0, .08), 0 4px 12px rgba(0, 0, 0, .07), 0 18px 44px rgba(0, 0, 0, .13)   # 菜单、提示条、悬停说明
  sh-dialog: 0 0 0 .5px rgba(0, 0, 0, .08), 0 24px 72px rgba(0, 0, 0, .24)   # 确认框、弹出窗口
  sh-drag: 0 0 0 .5px rgba(0, 0, 0, .08), 0 14px 36px rgba(0, 0, 0, .18)   # 拖动中
  sh-panel: 0 0 0 .5px rgba(0, 0, 0, .04), 0 8px 28px rgba(0, 0, 0, .06)   # 玻璃板的影子
  sh-player-panel: inset 0 0 0 .5px rgba(255, 255, 255, .12), 0 0 0 .5px rgba(0, 0, 0, .2), 0 8px 28px rgba(0, 0, 0, .28)   # 视频上浮起来的深色菜单、音量条
  sh-player-line: inset 0 .5px 0 rgba(255, 255, 255, .14)   # 深色菜单里的横分隔线
  sh-player-bar: inset 0 0 0 .5px rgba(255, 255, 255, .12), 0 4px 16px rgba(0, 0, 0, .18)   # 视频控制栏：一圈很淡的亮边，轻轻浮起来
  sh-tip: 0 4px 12px rgba(0, 0, 0, .18)   # 悬停说明（深灰小条）
  sh-push: -18px 0 40px rgba(0, 0, 0, .07)   # 详情从右边推进来的那一下，左边缘一层很淡的影子
  sh-page: 0 0 0 .5px rgba(0, 0, 0, .08), 0 1px 3px rgba(0, 0, 0, .06), 0 8px 24px rgba(0, 0, 0, .07)   # PDF 每一页：浮在纸上的白纸，比白块的影子深一档才显得出纸边
  sh-field: inset 0 0 0 1px var(--c-hairline-strong)   # 输入框聚焦时的那一条细边
  sh-field-error: inset 0 0 0 1px var(--c-danger)   # 输入框里写得不对：一圈红细边
  sh-key-ask: 0 0 0 1px var(--c-accent), 0 0 0 4px var(--c-accent-soft)   # 设置「快捷键」里等着按键的那一格
  sh-outline: inset 0 0 0 .5px var(--c-hairline-strong)   # 只描一圈细边、不垫底的：「＋ 标签」胶囊、键帽
  sh-sep: inset .5px 0 0 var(--c-hairline-strong)   # 竖分隔线：画在 line-box 宽的格子左半边（胶囊组里两组按钮之间）
  sh-line-top: inset 0 .5px 0 var(--c-hairline)   # 横分隔线：画在 line-box 高的格子上半边（菜单里分组之间）
  sh-line-bottom: inset 0 -.5px 0 var(--c-hairline)   # 横分隔线画在下沿：详情里评论区那一条、「其他人的评论」那一行
  sh-line-left: inset .5px 0 0 var(--c-hairline)   # 竖分隔线画在左沿：「了解更多」里三个数字之间（待定第 35 张）
  sh-line-below: 0 .5px 0 var(--c-hairline)   # 横分隔线画在外面、贴着下沿：通栏列表顶上那一条（里面垫着纸色，画在里面会被盖住）
  sh-line-sides: -.5px 0 0 var(--c-hairline), .5px 0 0 var(--c-hairline)   # 列表收成居中一栏时两边各一条竖线（窗口宽、没开详情）
  sh-quote-bar: inset 3px 0 0 var(--c-hairline-strong)   # 长文里引用的那段左边一条竖线
  sh-tip-edge: inset 0 0 0 .5px var(--c-tip-edge)   # 悬停说明那条深灰小条的描边
  sh-image-edge: inset 0 0 0 .5px var(--c-hairline)   # 图片、头像外圈一条极细的边（盖在图上面画）：白图不会化进白块里
  sh-context: inset 0 0 0 2px var(--c-accent)   # 右键没选中的那条：灰块的位置画一圈强调色的框，菜单关掉就没
  sh-marquee: inset 0 0 0 1px var(--c-accent)   # 在列表空白处拖出来的框选框：一圈强调色细边，里面是 c-accent-soft
  sh-hit: inset 0 0 0 2px var(--c-accent)   # 按意思搜命中的那张图（列表那一行里那一格、行下面那一小张、点开后详情里那一张）：一圈强调色的框（搜索第 07 张）

图标:
  icon-sm: 11px   # 小：行里的小按钮、标签胶囊、说明旁
  icon-md: 13px   # 中：侧栏、菜单、列表
  icon-lg: 15px   # 大：工具栏
  icon-xl: 22px   # 只给空状态、确认框上面那个大图标

头像:
  avatar-xs: 20px   # 一行小字旁
  avatar-sm: 38px   # 工具栏里（和按钮一样高）
  avatar-md: 40px   # 名字加 @账号两行
  avatar-lg: 56px   # 作者卡
  avatar-xl: 88px   # 作者主页

零件尺寸:
  h-control: 38px   # 玻璃上的按钮、胶囊组、分段切换
  h-control-in: 30px   # 胶囊组里每一格、分段切换的灰色小胶囊
  h-count: 16px   # 侧栏底部收件箱图标右上角那颗条数小胶囊多高（最窄也这么宽，圆的）
  inbox-link-min: 120px   # 收件箱一行小字里链接至少这么宽，窗口窄得放不下就整段不写
  h-row: 30px   # 侧栏、分类树的行
  h-source: 56px   # 侧栏最上面一格来源（图标在上、名字在下）
  h-menu-item: 26px   # 菜单项
  h-menu-choices: 34px   # 菜单里直接挑的一行（播放速度、清晰度）
  menu-choices-w: 196px   # 这一行小胶囊多宽（几行都一样宽，上下对齐）
  h-menu-choice: 22px   # 这一行小胶囊里的每一格
  h-set-row: 48px   # 设置里的一行
  h-set-row-2: 68px   # 设置里带一行说明的行
  set-source-col: 88px   # 设置「收集」里来源总表右边每一列勾的宽
  set-text-min: 100px   # 设置里一行左边的字至少这么宽，再窄右边的按钮就排到下一行
  prose-hang-wide: 26px   # 详情正文里两位数、表情开头的行，字从这里开始（一位数是 sp-20，点和横杠是 sp-16）
  h-foot: 52px   # 详情最底下钉着的那一条（分类、为什么收、复制路径）
  h-prop-row: 40px   # 属性表、浮层里的一行：详情的处理和视频文字、入库窗口的相关条目
  prop-key-w: 56px   # 属性表左边那一列名字（「视频文字」）的宽：右边的值从同一条线开始
  h-field: 30px   # 搜索框、表单框
  h-tag: 24px   # 标签胶囊
  tag-edge-w: 1px   # 还没定的胶囊（「可能是 …」）那一圈虚线多粗
  h-btn: 30px   # 主要、次要、危险按钮
  h-btn-sm: 26px   # 行里、卡片里的小按钮
  h-row-btn: 28px   # 行里只有图标的小按钮（悬停出浅灰圆）
  h-row-actions: 32px   # 推文下面那一排（互动数，以后加上常用按钮）多高
  h-play: 52px   # 视频正中的播放按钮（深色半透明的圆，里面一个白三角）
  h-slide-go: 36px   # 多图左右滑的两颗圆箭头（深色半透明圆、白箭头）
  h-kb-go: 36px   # 知识库底下那个框右边的圆按钮
  player-track: 4px   # 视频控制栏的进度条、音量条多粗
  player-thumb: 12px   # 进度条、音量条上的白圆钮
  player-volume-h: 104px   # 喇叭上面竖着的音量条（连胶囊）多高
  player-narrow: 300px   # 视频画面窄过这个数，控制栏收掉总时长和喇叭
  player-spinner: 32px   # 视频在等缓冲时正中转的圈
  h-section-bar: 48px   # 详情里分区的标题条（评论区、GitHub 的说明书，往下滚时停在工具栏下面）和「其他人的评论 · N 条」那一行
  h-badge: 18px   # 名字后面的小标（作者补充）多高
  thread-line: 1px   # 推文串、评论一串里头像之间的连线（比 X 的 2 细，看着轻）
  check-size: 16px   # 勾选框
  switch-w: 38px   # 开关的宽
  switch-h: 22px   # 开关的高
  switch-knob: 18px   # 开关里的白圆点（按住时拉长到开关的高）
  count-min-w: 20px   # 数字胶囊最窄（一位数也是个小胶囊，不是竖条）
  dot: 8px   # 状态小点
  status-mark: 28px   # 设置里有状态的行左边那一格，状态标记（绿勾、进度圈、黄点、红点、灰点）在里面居中（待定第 35 张）
  status-ring: 16px   # 状态标记的进度圈多大：和绿勾（图标 lg）差不多大
  status-ring-w: 4   # 进度圈的粗细：按 36 格的画布算，画出来约 2 像素
  hit-min: 20px   # 能点的地方最小这么大（Mac 上的惯例）；看着比它小的按钮，点的范围也撑到它
  focus-w: 3px   # 键盘焦点那一圈的粗细
  line-box: 1px   # 画分隔线用的格子：线只画在它的一半（0.5），见「三、颜色」的分隔线
  menu-min-w: 200px   # 菜单最窄
  menu-max-w: 320px   # 菜单最宽（名字再长就省略）
  tip-max-w: 360px   # 悬停说明最宽（很长的，比如文件路径，折行）
  panel-w: 260px   # 小面板（放进分类：上面一个搜索框，下面勾选的一列）的宽
  grown-w: 440px   # 详情最底下那本书点开的小面板：一行放得下二十六七个字
  grown-h: 500px   # 同上，那几段最高到这里，再多在里面滚
  pick-list-max-h: 260px   # 小面板里那一列最高（分类多了在里面滚）
  save-heard-max-h: 200px   # 拆解进度里点开的 AI 回复最高（长了在里面滚）
  icon-cell: 36px   # 换分类图标的小面板：一格多大（八列）
  icon-pick-h: 324px   # 换分类图标的小面板：格子那一块的高（搜到几个都这么高，打字时面板不跳）
  drag-card-w: 264px   # 拖起来的小卡片的宽（头像、名字、正文前两行）
  drag-stack: 6px   # 拖几条时卡片一张比一张往右下错开多少
  drag-label-top: 74px   # 拖着时卡片下面「放进「…」」那一小条离卡片顶多远（一张卡片两行字的高再空一点）
  stack-w: 300px   # 选了几条时详情里那一叠卡片的宽（照新原型 样式-列表.css 的 stack-cards）
  stack-h: 150px   # 那一叠占多高（三张往下错开以后）
  stack-step: 10px   # 叠着的卡片一张比一张往下错开多少
  stack-tilt: 2.5deg   # 一张比一张斜多少（最上面那张往右斜、最底下那张往左斜）
  stack-shrink: .03   # 一张比一张小多少（越往后越小，看得出叠在后面）
  h-dir-row: 52px   # 作者目录的一行（头像 40，名字、@账号两行）
  dir-card-w: 96px   # 作者目录「最常收藏」那一张的宽（头像 56，下面名字、几条）
  dir-meta-w: 96px   # 作者目录一行右边几条、最近收藏那一列：放得下最长的「2025年6月19日」，左边的置顶按钮每行在同一条竖线上
  dir-idx: 16px   # 作者目录右边字母条上一个字母的格子
  banner-h: 180px   # 作者页资料卡上面那块横幅的高
  profile-actions-h: 40px   # 作者页资料卡右上那一排按钮（置顶、打开主页）占的高：大头像压在横幅上，名字从它下面开始
  h-toast: 40px   # 提示条的高
  toast-max-w: 440px   # 提示条最宽（话再长就省略，鼠标停上去看全）
  dialog-w: 420px   # 确认框、选择框的宽（靠左的宽框，待定第 35 张）
  dialog-btn-min-w: 88px   # 确认框、选择框里的按钮最窄：两个字的「取消」「保留」也不局促
  viewer-max-w: 86vw   # 看大图时图最宽：窗口宽的 86%（比这小的图照原大小，不放大）
  viewer-max-h: 82vh   # 看大图时图最高：窗口高的 82%（上面留出红绿灯、张数那一条）
  viewer-nav: 44px   # 看大图左右两边翻页的圆按钮
  viewer-fail-w: 360px   # 看大图里图没打开时那一块说明的宽
  viewer-lost-ratio: 4 / 3   # 看大图里原网站拿不到的那张替换图，不知道原图多大时照这个比例（媒体下载第 01 张）
  empty-badge: 52px   # 空状态上面那个浅灰圆底的大图标
  empty-note-w: 320px   # 空状态那句说明最宽（再长就折行）
  slider-knob: 20px   # 滑块的白圆钮（新原型 样式-设置.css 的 set-range）
  slider-track: 4px   # 滑块的轨道粗细
  h-store-bar: 10px   # 设置里资料库空间占用那一条分段条的高（新原型 样式-设置.css 的 set-store-bar）
  h-stat-chart: 112px   # 设置「统计」里最近 30 天那一排小柱子的高
  stat-bar-w: 12px   # 那一排小柱子每根的宽
  stat-col: 88px   # 「统计」的表里每一列数字的宽（表头和数字都靠右对齐）
  stat-meter-w: 240px   # 「统计」里作者那一行比多少的细条的宽
  h-stat-meter: 4px   # 那根细条的高
  stat-legend-min: 192px   # 「统计」占用空间那条下面一格最窄多宽：最长的「本地模型和运行环境 未下载」一行放得下
  paper-pick-w: 80px   # 外观里一种纸（纸样加名字）占多宽
  paper-swatch-w: 64px   # 纸样的宽
  paper-swatch-h: 44px   # 纸样的高
  paper-pick-ring: 2px   # 选着的那种纸四周那一圈强调色的粗细，画在纸样的边上
  ask-w: 340px   # 底下的框收着时多宽
  h-ask: 44px   # 收着时多高
  ask-w-on: 720px   # 开着时最宽（那一栏窄就跟着窄，两边各留 12）；展开说过的话时能拉宽
  h-ask-on: 48px   # 开着时打字那一行多高
  ask-bottom: 22px   # 离窗口底边
  ask-room: 90px   # 每一页滚到底时，最后一样东西离底边至少这么多：框（22 + 44）盖不着它，再空 24
  h-ask-row: 48px   # 开着时上面列着的一行（题目、下面一行小字）
  h-ask-line: 38px   # 开着时上面只有一行字的：能说的几句、另一种用法
  h-ask-bar: 40px   # 展开说过的话时最上面那一条：按住能拖，右边几颗按钮
  ask-grip-w: 36px   # 那一条正中的把手
  h-ask-grip: 4px
  ask-share: .75   # 展开说过的话，没拉过的最高占工具栏底下那一截的几成（多了在里面滚）
  ask-min-w: 360px   # 展开着最窄拉到多少
  ask-min-h: 160px   # 展开着最矮拉到多少
  ask-edge: 10px   # 展开着的上边、左右两边，按得住的那一圈有多厚（一半在框外面）
  h-ask-pick: 38px   # 助手摆出来等用户点的一行（只有一行字的）
  h-ask-ref: 42px   # 答的下面列着的一样东西（收藏、主题、提示词）
  ask-cite: 16px   # 答里的小数字：多大一颗
  ask-stop: 10px   # 「停止」那颗按钮里的小方块
  ask-ring: 1.5px   # 在答的时候绕着框走的那道光有多粗
  ask-haze: blur(12px)   # 光底下那一层晕
  palette-w: 640px   # ⌘K 的宽（新原型 样式-列表.css 的 palette）
  palette-max-w: 92vw   # 窗口窄时它们最宽：窗口宽的 92%
  palette-drop: 14vh   # 它们离窗口顶多远：窗口高的 14%（偏上，不在正中）
  h-palette-top: 56px   # 顶上那一行（放大镜、大字输入行）最矮多高
  palette-list-max-h: 440px   # 下面那一列最高（多了在里面滚）
  palette-list-max-vh: 56vh   # 窗口矮时下面那一列最高：窗口高的 56%
  h-palette-row: 44px   # 下面那一列的一行
  palette-ic: 28px   # 一行左边的图标格子（作者是头像）
  keycap: 20px   # 键帽（面板底下「↩ 搜索」的 ↩）最小的宽和高
  key: 24px   # 设置「快捷键」里的一颗键：最小的宽和高
  key-glyph-shift: 1.5px   # 键里的 ↩ 往下挪这么多，墨迹才在正中
  key-bracket-shift: 1px   # 键里的方括号往上挪这么多，墨迹才在正中
  key-ask-w: 144px   # 设置「快捷键」里等着按键的那一格最窄
  sheet-w: 640px   # 弹出窗口的宽（照 Mac 的 sheet，从窗口顶部滑下来；新原型 浮层.js 的 sheet）
  sheet-w-narrow: 560px   # 窄一点的弹出窗口：设置里模型的「了解更多」
  first-run-w: 560px      # 第一次打开 himind 那一屏（只问资料库放哪）中间那一栏的宽
  guide-stage-max: 880px   # 安装插件那一屏（一步一屏）示意图最宽多宽
  guide-stage-min: 420px   # 示意图最窄多窄（窗口再矮也不比这窄）
  guide-room: 300px   # 示意图以外上下要占的高：顶上留给红绿灯的一条、步骤条、下面的字和按钮（窗口矮时示意图按剩下的高缩）
  guide-cap-h: 118px   # 示意图下面那段字最多占的高（小标题、标题、两行说明、等待那一行）：每一步都留这么高，换步时示意图和按钮不上下跳
  sheet-w-wide: 720px   # 宽一点的：整理备份
  sheet-max-w: 94vw   # 窗口窄时弹出窗口最宽：窗口宽的 94%
  sheet-h-steps: 680px   # 几步换着显示的弹出窗口定的高（整理备份）：换步时窗口不忽高忽低、底下的按钮不跳
  sheet-head-h: 28px   # 弹出窗口的页头最矮多高：右边有步骤条和没有的一样高
  h-progress: 4px   # 进度条（设置里下载模型）
  h-progress-lg: 6px   # 大的进度条（本地处理已处理多少）
  progress-w: 120px   # 放在一行右边的进度条多宽
  time-input-w: 68px   # 设置里填几点几分的小框（本地处理的时间段）
  set-pick-w: 168px   # 设置「AI 功能」功能分配那一列的下拉框，一样宽、右边一列整齐
  qr: 152px   # 设置「收集」里 iPhone 那一页快捷指令的二维码：iPhone 相机隔一臂远对着屏幕认得出（图里自带白边，深色模式也是白底黑格）
  step-mark: 22px   # 设置「收集」里 Telegram 那一页三步左边那个圆（第几步、做完了打勾）
  form-label-w: 112px   # 添加、编辑模型的窗口里左边一列字（名称、接口地址、模型名、密钥）的宽
  form-status-h: 16px   # 那个窗口里框下面写测试结果的一行：空着也占着，结果出来时窗口不变高
  facts-key-w: 88px   # 弹出窗口里「放在哪里」「从哪里下」那几行左边一列的宽
  step-dot: 20px   # 弹出窗口页头步骤条上的圆（整理备份、装插件的引导；整理备份确认那一步的序号圈、清单的图标和它一样宽，对成一列）
  step-line: 28px   # 步骤之间的那一小段线
  h-tidy-row: 52px   # 整理备份清单的一行（标题、一行小字两行，加上下留白）；长列表先照它估
  kb-art-left: 270px   # 知识库主题页三栏时，正文左边留给来源和那束线
  kb-art-left-wide: 336px   # 内容区很宽（1400 起）时
  kb-art-left-tight: 240px   # 三栏挤一挤（不到 1140）时
  kb-art-left-slim: 232px   # 内容区 720 到 879、三栏还留着时
  kb-art-mid: 540px   # 主题页三栏时正文的宽
  kb-art-w: 648px   # 内容区很宽时正文的宽
  kb-art-one: 600px   # 主题页只剩一栏时正文最宽
  kb-src-w: 172px   # 主题页左边来源那一栏
  kb-src-w-wide: 216px
  kb-src-w-tight: 144px
  kb-proof-w: 372px   # 主题页右边依据那一栏最宽
  kb-proof-mid: 220px   # 两栏、挤一挤时依据那一栏
  kb-side-slim: 132px   # 同上，右边那一栏
  kb-page-w: 1500px   # 主题页、条目页最宽
  kb-page-top: 96px   # 主题页正文起笔离内容区顶
  kb-page-foot: 180px   # 知识库的页底下留给那个框
  kb-src-row: 26px   # 左边来源一行高
  kb-src-icon: 16px   # 左边来源图标那一格
  kb-date-w: 64px   # 更新记录放日期那一列，往年的带年份时跟着让宽
  kb-head: 22px   # 依据栏顶上那一行高
  kb-mark: 13px   # 一句说法的标记（那片银杏叶）多大
  kb-mark-listed: 14px   # 没写进正文的那几条，左边那片
  kb-leaf-gap: 1px   # 句末的叶子离前面的字、后面的小数；表里那一行矮，叶子的框也往上多留这么多
  kb-twig-leaf: 14px   # 题目下面那排叶子，一片占多宽
  kb-twig-h: 24px   # 那一排多高
  kb-toc-gap: 28px   # 左边的目录离上面的来源
  kb-bar: 4px   # 表里每行底下的横条多粗
  kb-bar-rank: 6px   # 榜上名字后面的横条多粗
  kb-rank-row: 28px   # 榜一行多高
  kb-when: 148px   # 主题页「结论」左边写情况的那一栏；常见误解、下面收着的各节，左边也是这么宽
  kb-choice-line: 32px   # 结论里右边那个选择一行多高：左边引过来的线走在它正中
  kb-when-drop: 4px   # 左边写情况的字往下让多少，和右边那个大字坐在同一条线上
  kb-sheet-pad: 28px   # 看一条收藏原文：纸两边留白
  kb-shot-h: 120px   # 纸上的小图多高
  # 主题页照定稿的几个间距（通用间距表里没有的）
  kb-s5: 5px
  kb-s7: 7px
  kb-s9: 9px
  kb-s10: 10px
  kb-s14: 14px
  kb-s15: 15px
  kb-s18: 18px
  kb-s22: 22px
  kb-s30: 30px
  kb-s34: 34px
  kb-s52: 52px
  kb-intro-w: 340px   # 知识树左上角那几句话多宽
  kb-legend-w: 22px   # 知识树右上角图例里的小图
  kb-legend-h: 12px
  kb-peek-w: 324px   # 知识树停在叶子上出的小卡多宽
  kb-peek-list: 368px   # 小卡里的名单最高多高（十行半）：十个放得下，再多露半行让人知道能滚
  # 知识库的五种列表
  kb-shelf-w: 76px   # 一组的名字占左边这么宽
  kb-shelf-gap: 64px   # 组和组之间
  kb-wall-gap: 24px   # 提示词墙列和列之间
  kb-wall-vgap: 34px   # 提示词墙上下两张之间
  kb-card-col: 234px   # 提示词卡片一列最窄
  kb-card-cuts: 9px   # 片长那根线的高（换一次镜头打一个结）
  kb-read-w: 1060px   # 写作方法一条最宽
  kb-read-lead: 96px   # 写作方法左边：组名那一栏加一段空（内容区很宽时第一句再让 8）
  kb-read-gap: 56px   # 写作方法两条之间
  kb-read-apart: 96px   # 写作方法两组之间
  kb-quote-w: 660px   # 第一句最宽
  kb-aside-w: 200px   # 右边来源和数那一栏
  kb-aside-gap: 72px
  kb-aside-mid: 176px   # 内容区不到 1400 时右边那一栏
  kb-aside-gap-mid: 60px
  kb-quote-tight: 560px   # 内容区不到 1140 时第一句最宽
  kb-aside-tight: 160px
  kb-aside-gap-tight: 40px
  kb-rate-w: 360px   # 存下来的比例那根线占的地方
  kb-rate-tight: 280px   # 内容区不到 1140 时那根线占的地方
  kb-op-letter: 27px   # 第一句一个字多宽、一行多高、这句以外多高（还没画出来时估高用）
  kb-op-line: 40px
  kb-op-rest: 112px
  kb-pick-w: 1240px   # 选题、工具最宽
  kb-pick-star: 44px   # 星那一栏
  kb-pick-side: 280px   # 选题右边的短栏和来源
  kb-pick-side-mid: 248px
  kb-pick-label: 56px   # 短栏名字那一列
  kb-pick-say-w: 620px
  kb-pick-main: 640px   # 以下几个是估高用：题目那一栏多宽、题目一个字多宽、一行多高
  kb-pick-letter: 32px
  kb-pick-line: 46px
  kb-pick-say-letter: 17px
  kb-pick-say-line: 30px
  kb-pick-rest: 90px
  kb-tool-w: 228px   # 工具一格最窄
  kb-tool-h: 108px   # 每格一样高：名字一行、做什么用三行
  kb-face-w: 40px   # 首字那个方块
  kb-face-r: 10px
  kb-face-big: 72px   # 工具条目页题目左边那一格
  kb-face-big-r: 17px
  kb-face-mid: 60px   # 内容区不到 1140 时
  kb-face-mid-r: 14px
  kb-num-label: 28px   # 条目页「看」「存」那一列
  kb-find-w: 212px   # 工具栏里「查找说法」那一格
  kb-find-slim: 148px   # 工具栏挤的时候「查找说法」那一格
  kb-wv-side: 216px   # 查阅那种列表左右两栏（来源、主题）
  kb-wv-side-tight: 172px
  kb-wv-gap: 64px
  kb-wv-w: 1500px   # 查阅那种列表一组最宽
  kb-wv-src-mid: 200px   # 内容区不到 1400 时左栏、右栏、栏间
  kb-wv-tops-mid: 192px
  kb-wv-gap-mid: 58px
  kb-wv-gap-tight: 52px   # 内容区不到 1100 时
  kb-wv-clear: 28px   # 句子右边、主题左边给线让出的空
  kb-wv-letter: 17px   # 以下几个是估高用：句子一个字多宽、一行多高、一组最少多高
  kb-wv-line: 36px
  kb-wv-least: 80px
  # 知识库的待归类和最近更新
  kb-wt-src: 372px   # 待归类左边几条收藏那一栏
  kb-wt-src-mid: 280px   # 内容区不宽时
  kb-wt-gap: 176px   # 中间那一束线收拢的地方
  kb-wt-gap-mid: 128px
  kb-wt-row: 76px   # 左边一条收藏高：来源一行加两行原话
  kb-wt-tip: 34px   # 叶子离右边的字多远
  kb-wt-leaf: 13px   # 叶子多大（每多一条收藏大 1）
  kb-feed-w: 372px   # 最近更新右边那一栏
  # 在知识库里找到的
  kb-found-w: 384px   # 右边那一栏
  kb-found-w-wide: 468px   # 内容区到 1400 时

零件的状态:
  disabled-opacity: .45   # 强调色底的按钮、开关不能点时整颗变淡（灰底的按钮不能点时是字变淡）
  breathe-dim: .3   # 状态小点「处理中」呼吸到最暗时的不透明度
  breathe-scale: .75   # 呼吸到最暗时缩到多大
  dir-idx-scale: 1.5   # 作者目录字母条上按着、拖到的那个字母放大到多大
  float-in-scale: .98   # 菜单出现时从多大放大到原样（从贴着按钮的那一角长出来）
  pop-in-scale: .88   # 悬停才浮出来的圆按钮（视频卡片正中的播放、轮播两边的箭头）从多大放大到原样
  dot-on-scale: 1.15   # 图片轮播的翻页点：轮到的那一个放大到多大
  card-hover-scale: 1.02   # 悬停在图墙的卡片上时，图在框里轻轻放大到多大
  dialog-in-scale: .96   # 确认框出现时从多大放大到原样
  drop-in-scale: .97   # 拖文件进窗口的那张卡片从多大放大到原样
  play-hover-scale: 1.06   # 视频详情的播放按钮：指着时放大到多大
  play-press-scale: .96   # 按下去时缩到多大
  palette-in-y: -10px   # ⌘K 出现时从上面这么远落下来（同时从 float-in-scale 放大到原样）
  sheet-in-y: -18px   # 弹出窗口从上面这么远滑下来
  sheet-out-y: -12px   # 关的时候往上收这么远再消失
  swap-in-x: 14px   # 弹出窗口换到下一步时，新的一步从右边这么远滑进来

层级:
  z-walk: -1   # 知识库换页时走过去的那张画布：垫在新页的字、底下那个框下面，和页面自己的线在同一层
  z-divider: 1   # 列表和详情之间的分隔线：压在详情自己的底色上面（公众号铺满时底色一直盖到线底下）
  z-sticky: 5   # 详情里往下滚时停在工具栏下面的那一条（评论区、说明书、视频的播放区）：盖住底下滚过去的评论、文字稿；知识树停在叶子上的小卡也在这一层（盖住树上的名字和四周的说明），左上角那块说明、分支页竖着的名字也在这一层、写在小卡前面
  z-peek: 1000   # 侧栏收起后浮出来，盖在列表、详情上面（提示条、菜单还在它上面）
  z-ask: 1100   # 底下的框：盖着列表、详情和浮出的侧栏，看大图、提示条、菜单还在它上面
  z-viewer: 1500   # 看大图：盖住整个界面（浮出的侧栏也在它下面）；提示条、菜单、悬停说明还在它上面（存图片的那个菜单、存好了的提示条）
  z-guide: 1600   # 设置里打开的安装插件引导：铺满窗口，盖住整个界面；提示条、菜单、悬停说明还在它上面
  z-drop: 1800   # 拖着文件进窗口的蒙层：盖住整个界面和看大图；提示条还在它上面（收不了的说一声）
  z-toast: 2000   # 右下角的提示条：在页面上面、菜单下面
  z-sheet: 2500   # 弹出窗口和它背后压暗的那层：盖住提示条；窗口里点开的菜单、确认框还在它上面
  z-menu: 3000   # 菜单（右键、「更多」、下拉）
  z-palette: 3500   # ⌘K 和它背后接点击的那层（不压暗）：盖住菜单、提示条；确认框、悬停说明还在它上面
  z-dialog: 4000   # 确认框和它背后压暗的那层：盖住提示条，开着时别的都点不到
  z-drag: 4500   # 拖起来的小卡片、框选框：盖住菜单、提示条、确认框，悬停说明还在它上面（拖的时候不出说明）
  z-tip: 5000   # 悬停说明：最上面

动效:
  motion-scale: 1   # 整体快慢（减少动态效果时变小）
  t-layout: 460   # 布局：临界阻尼的弹簧，起步柔和、不回弹
  t-control: 240   # 控件
  t-celebrate: 420   # 庆祝（标星时轻弹一下）
  t-swap: 180   # 换内容
  t-fast: 120   # 悬停
  t-tick: 90   # 时间轴横线：鼠标离开后缩回（鼠标在轴上时跟手、不过渡）
  t-stagger: 40   # 先后错开：一块里的东西比外框晚这么一点再动（详情的字比那一栏晚出来）
  t-breathe: 1400   # 状态小点呼吸一次
  t-ask-turn: 2600   # 助手在答时那道光绕框一圈
  t-lit: 2200   # 助手刚改好的一处（报告的一段、改动里的一处），底下那层浅蓝亮多久
  t-walk: 720   # 知识库里走进一层、走回来：线从原处走到新处
  t-grow: 1700   # 最近更新点中一回：线从那一条落进土里，再长到叶子；找到的主题引线也用它
  ease-layout: linear(0, .059, .185, .328, .463, .582, .68, .758, .819, .866, .902, .928, .948, .962, .973, .981, .986, .99, .993, .995, 1)
  ease-control: cubic-bezier(.34, 1.25, .6, 1)
  ease-out: cubic-bezier(.2, .8, .2, 1)
  ease-walk: cubic-bezier(.45, .02, .09, 1)   # 起步利落，落定时慢下来
  dur-layout: calc(var(--t-layout) * var(--motion-scale) * 1ms)
  dur-control: calc(var(--t-control) * var(--motion-scale) * 1ms)
  dur-swap: calc(var(--t-swap) * var(--motion-scale) * 1ms)
  dur-fast: calc(var(--t-fast) * var(--motion-scale) * 1ms)
  dur-tick: calc(var(--t-tick) * var(--motion-scale) * 1ms)
  dur-breathe: calc(var(--t-breathe) * var(--motion-scale) * 1ms)
  dur-ask-turn: calc(var(--t-ask-turn) * var(--motion-scale) * 1ms)
  dur-lit: calc(var(--t-lit) * var(--motion-scale) * 1ms)
  dur-walk: calc(var(--t-walk) * var(--motion-scale) * 1ms)

减少动态效果 @ @media (prefers-reduced-motion: reduce) | :root:
  motion-scale: .35
  breathe-scale: 1   # 呼吸只变淡、不缩放

骨架:
  win-inset: 8px   # 玻璃板离窗口边
  panel-gap: 8px   # 侧栏和内容板之间
  block-inset: 8px   # 白块离内容板边、白块和白块之间
  tb-band: 54px   # 工具栏那一条（上下各留 8，中间 38 高的按钮）
  traffic-x: 34px   # 红绿灯第一颗的圆心离窗口左边；高和工具栏那一条的中线一样（外框照网页说的位置摆系统的红绿灯）
  traffic-w: 52px   # 红绿灯三颗连间距占的宽：侧栏收起、详情铺满时，工具栏左边给它让出这么宽
  sidebar-w: 272px   # 侧栏宽
  sb-pad: 8px   # 侧栏里的行离侧栏边
  row-pad: 8px   # 行里图标离行的左边
  lead-w: 20px   # 侧栏图标那一列
  lead-gap: 8px   # 图标和字之间
  row-inset: 8px   # 列表里选中块离白块边
  row-gap-y: 1px   # 行的灰块（悬停、选中）上下各缩进多少：行高不变，相邻两行的灰块之间留一道 2 的缝，不拼成一大块
  crop-y: 12%   # 图裁掉一截时留哪一段：离顶这么多，人脸、网页标题多半在上面
  row-x: 28px   # 列表里内容离白块边
  list-top: 12px   # 列表第一条离白块顶
  wall-top: 8px   # 图墙第一排比列表顶（list-top）再低多少：选中的那一圈不贴着工具栏；看的那几种详情的第一张图照它让，左右对齐
  card-ring: 2px   # 图墙里选中的那一张，图外面那一圈多粗，和图之间也隔这么宽
  h-card-tag: 18px   # 压在图上的小角标（几张、时长、星）多高
  card-col-min: 220px   # 卡片墙（小红书、Instagram 的瀑布流）一列最窄
  card-col-w: 250px   # 一列最想要的宽：按它算放几列，再把几列铺满
  card-col-max: 280px   # 一列最宽
  photo-head-h: 44px   # 图片墙里月份那一行多高；往下滚时停在工具栏下沿
  photo-size-w: 96px   # 工具栏上调图片大小的那条滑块多长
  reading-w: 600px   # 列表和详情正文那一栏
  list-split-w: 648px   # 开着详情时列表白块的宽（推文那一栏 + 两边各一条 lane）
  lane: 24px   # X 列表右边时间轴那条窄道；左边也让出一样宽，内容左右对称（窗口宽、两边本来就空着时看不出来）
  rail-reach: 18px   # 时间轴鼠标碰得到的范围比窄道往左多出这么宽：不用对准，又碰不到行尾的按钮
  rail-step: 10px   # 时间轴上一根根横线的间距（最大；根数多了变小）
  rail-step-min: 6px   # 间距最小；再小就从最早的一年起，把整年并成一根
  rail-pad: 16px   # 第一根之上、最后一根之下多出的可点范围（鼠标从上下滑进来也接得住）
  rail-tick: 6px   # 横线平时的长
  rail-tick-here: 10px   # 「你在这里」那根的长
  rail-tick-max: 20px   # 鼠标正对着的那根放大到的长（像程序坞，离得越远越短，大约影响上下各三根）
  rail-tick-h: 2px   # 横线的粗
  rail-tick-x: 3px   # 横线离白块右边
  rail-fade: .2   # 横线平时的深浅（主文字色的几成）
  rail-fade-here: .55   # 「你在这里」那根的深浅
  list-min-w: 400px   # 列表最窄（拖分隔线最窄拖到这；没开详情时列表那一栏也不窄过它，侧栏开着放不下就收起）；侧栏收起时再宽出红绿灯和「显示侧栏」那一截，工具栏才放得下
  detail-min-w: 460px   # 详情最窄（13 寸屏 1440 宽时侧栏、列表、详情三栏放得下）
  detail-read-w: 640px   # 读的一组正文宽（X、Reddit、公众号、网页、文件、知识库）
  detail-media-w: 720px   # 看的一组正文宽（小红书、Instagram、抖音、哔哩哔哩、YouTube、视频、GitHub）
  wechat-col-w: 677px   # 微信自己把正文那一栏最宽定成这么多（连两边各 20）：详情最底下那一条照它对齐，和原版里的字才在一条线上
  detail-page-w: 680px   # 公众号原版那么宽：微信正文 640，两边照微信各留 20（原版自己的留白，不另留）；详情比它宽时原版停在正中，窗口变窄时先缩列表保住它
  list-page-min-w: 456px   # 公众号原版时列表最窄（保住原版时缩到这）：13 寸（1440 宽）侧栏、列表、详情 680 正好放下，工具栏的标题、筛选、搜索放得下
  detail-project-w: 552px   # GitHub 点开一个项目时详情那一栏（正文 496，两边各 28）：墙是主角，窗口多宽多出来的都给墙
  detail-gutter: 28px   # 详情比正文窄时两边留的
  paper-pad: 72px   # 铺满阅读时正文那一栏每边多留的宽
  toc-w: 200px   # 长文目录那一栏
  toc-gap: 32px
  toc-pop-w: 240px   # 放不下目录那一栏时，工具栏的目录按钮弹出的小目录多宽
  video-title-room: 144px   # 竖屏视频一打开时，播放区下面至少给标题、作者留这么高（播放区最高＝看得见的高度减它）
  video-play: 64px   # 视频详情播放区中间那颗圆的播放按钮
  video-play-card: 44px   # 视频卡片封面中间悬停才浮出来的播放按钮
  video-col-min: 240px   # 视频网格的列宽（哔哩哔哩、YouTube、本机视频）：最窄
  video-col-max: 300px   # 最宽（窗口变宽先加列，不把卡片拉大）
  video-tall-col-min: 170px   # 竖屏视频（抖音）的列宽：最窄
  video-tall-col-max: 210px   # 最宽
  project-col-min: 264px   # GitHub 封面墙的列宽：最窄
  project-col-max: 360px   # 最宽（封面 2:1，窗口变宽先加列）
  project-thumb-w: 132px   # 几个来源混着排时，GitHub 项目左边那张小封面（高是一半，正好一行名字、两行话）
  home-find-h: 88px   # GitHub 首页：大输入框那一行的高
  home-find-stuck-h: 52px   # 往下滚，它缩成一条贴在工具栏下面时
  home-plot-h: 64px   # 按月的柱子那一块的高
  home-bar-max: 56px   # 最高的那根柱子
  home-bar-min: 3px   # 收过一个就至少这么高
  home-wall-top: 44px   # 时间轴到第一排封面；月份写在这中间
  home-month-up: 26px   # 月份写在那一排封面上面多高
  home-heading: 52px   # 一堆的标题占多高（「意思相近的 5 个」）
  home-group-gap: 44px   # 一堆和下一堆隔多少
  home-s-min: 252px   # 平时一块最窄：1440 宽、侧栏开着时一排四个
  home-s-gap-y: 40px   # 上一排的字和这一排的月份之间也留得开
  home-s-text: 74px   # 平时封面下面的字：名字、最多两行说明
  home-m-min: 340px   # 剩不到五十个：一排三个，多一行分类和日期
  home-m-gap-y: 44px
  home-m-text: 102px
  home-l-min: 420px   # 只剩十来个：一排两个，再多三行介绍
  home-l-gap-y: 48px
  home-l-text: 160px
  home-solo-cover: 560px   # 只剩一个时封面最宽
  home-solo-w: 1160px   # 那一整块最宽
  home-start-h: 240px   # 第一次收星标的那一块：左边是字、右边一片星，高
  home-start-words: 560px   # 那一块里字和按钮最宽
  home-start-need-h: 52px   # 那一块下面「中文介绍」「封面」各一行的高
  home-start-need-name: 64px   # 这两行左边名字占的宽，后面的字对齐
  project-intro-min: 240px   # 点开一个 GitHub 项目，「能做什么」那几块一块最窄这么宽，两块并不下就排成一列
  video-time-w: 52px   # 视频文字稿左边那一列时间（「01:05」「1:02:03」）
  episode-h: 36px   # 多集的视频，选集一行的高
  file-badge-big-w: 44px   # 详情头上的文件类型角标（「PDF」「MD」）；列表里的和头像一样大
  file-badge-big-h: 54px
  pdf-page-ratio: 1 / 1.414   # 样例 PDF 一页的宽高比（A4）
  pdf-frame-room: 220px   # 真 PDF 交给系统预览时，预览框比窗口矮这么多（上面留给工具栏和文件头）
  pdf-frame-min: 480px   # 预览框最矮
  drop-card-w: 520px   # 拖文件进窗口时中间那张卡片最宽
  drop-icon: 56px   # 卡片上那颗蓝色的圆
  drop-edge-w: 2px   # 卡片的虚线边多粗
  note-img-w: 600px   # 小红书、Instagram 左右排时图那一栏
  note-side-w: 400px   # 右边作者正文评论那一栏
  note-cmt-pic: 120px   # 图文详情的评论里一张图多大（方的，点开看整张）
  vd-title-room: 144px   # 竖屏视频一打开时，播放区下面至少给标题、作者留这么高（播放区最高＝看得见的高度减它）
  dir-w: 760px   # 作者目录那一栏（新原型 作者目录.js）
  inbox-w: 760px   # 收件箱那一栏（一条后面跟着两颗按钮，比列表宽一些）
  hit-thumb: 40px   # 按意思搜命中的图不在列表那一行里（评论、推文串、引用里的）时，行下面那一小张多大（搜索第 07 张）
  settings-w: 800px   # 设置里分组块最宽（新原型 设置.js 那一栏 864＝它＋两边各 sp-32）
  settings-min-w: 600px   # 设置那一栏最窄：窄过它侧栏开着放不下就收起（再窄选模型的下拉框、按钮掉到文字下面；2026-12-05 用户定）
```

## 一、总体

himind 是一间只属于你的安静图书馆：收进来的推文、文章、笔记、视频都在这里，读得舒服、找得到、能交给 AI，精华沉淀进知识库。它要让人一眼觉得「这是 Mac 上的应用」，而且放在苹果推荐的那些应用旁边不掉档次。

六条原则：

1. **内容是主角，界面退后。** 界面只用苹果的系统灰加一个强调色；强调色跟随系统设置（原型默认蓝），只出现在主按钮、链接、开关、焦点和侧栏导航的图标上；选中、悬停都是灰块，不用彩色。只有知识库另有一种颜色：它是一棵树，线和叶子用从墨绿到新绿的四档（越新越亮），有争议、有误、还缺的用暗红（2026-12-23 用户点头的样子）。
2. **一个连续的空间，不是一页页翻。** 东西不会凭空出现或消失：详情从右边滑出、列表让位、关上滑回；换页记住看到哪，只更新变了的地方。
3. **常用操作一步可达。** 标星、分类鼠标一指到就在，存到知识库、复制给 AI、打开原帖在同一处的「更多」里，都能用键盘、右键、拖放完成。平时行上不摆按钮：摆着的是内容，不是工具（2026-12-22 用户定，界面整理第 02 张；先前是一排常驻）。
4. **按真实规模设计。** 每个列表都按数据量放大一百倍来想：上千个作者、几十万条收藏也要好用。
5. **每种内容保留它的母语。** 推文像 X，小红书像小红书，文章像文章；都装在同一套外框里。新平台挑最像它的一种列表：Reddit 和公众号、网页一样是文章列表（写明在哪个版块），点开是帖子本身：原帖、图和视频、评论一层层往里缩，和 Reddit 一样（不是 AI 的阅读页），Instagram 和小红书一样是瀑布流，抖音、哔哩哔哩、YouTube 是封面网格（抖音竖屏，封面竖着、列窄一些，播放区也是竖的；抖音的图文作品也在这张网格里，照视频卡片画、封面是第一张图、左上角「1/N」、不浮播放圆，点开是小红书那样的图文详情，翻页点是抖音红）。自己拖进来的视频也是封面网格，没有作者，写文件类型和大小，详情里直接播。拖进来的图片是一面一行行对齐的墙（图片页第 01 张，2026-12-23 用户从三个原型里选的）：一行里一样高，左右正好顶到边（侧栏收着时从窗口边算起，两边一样宽），横竖都隔 16，图不变形；特别扁的自己占一整行（调小到放得下了就和别的排在一起），手机长截图只露上半截、左下角写「长图」，很小的图不放大、四周垫一块底，一个月最后剩一两张的照原来的高靠左放；按月分段，月份那一行往下滚时停在工具栏下面，图很少时不分段、铺满一屏。平时图上没有字：指到了，名字和日期淡淡压在图的底部；搜索结果里名字一直露着。大小用工具栏的滑块、⌘+ ⌘- ⌘0、触控板双指开合调，每张从原来的位置滑过去，指着的那张停在原来的高度；调到哪记住。选中的一圈、右上角的按钮和小金星同别的图墙，动图左下角写 GIF、指到了才动。进来就是整面墙，不自己打开第一张；点一张，图从它那一格长大占满墙那一块（见下面「图片原地放大」）。GitHub 的项目是一面 2:1 封面的墙（GitHub这条线第 03 张，2026-12-23 用户看过小样定的）：一排排对齐，窗口变宽先加列，左右总顶到边（首页一块多宽照 home-s-min 那几档，作者页、废纸篓里一列 project-col-min 到 project-col-max 宽）；封面下面是名字（type-project，等宽字，一行）、一句话说清干什么（最多两行）、一行小字：语言（带一颗小圆点）、星数，右边哪天收的。那句话一行放得下就一行；放不下在逗号后面折，没有逗号的折成差不多长的两行，不从词中间断。没有封面的画星图：星点和连线照项目的编号算，同一个项目每次一样；颜色和左上角的图标照它的分类，没归类的是灰的、放 GitHub 的标志。进来是整面墙，不自己打开第一个；墙上面还有大输入框、分类条和时间轴，见下面「GitHub 的首页」。文件是一行一个（左边类型角标：PDF 红、MD 蓝，TXT 是灰的，Word 也是灰的、写 DOC），工具栏上的排序按钮只放图标：前面上下两个箭头说明是排序，后面一个图标是现在怎么排（时钟是按添加时间、Abc 是按文件名），点一下换成另一种，悬停写全。MD 照 Obsidian 的写法排成阅读页（够宽时左边有目录，和知识库一样）：开头的属性区不显示，表格、待办、提示框（按类型配颜色和图标）、代码块（带复制）都排出来，网址点了用浏览器打开，[[双链]] 指向收过的笔记的点了直接打开、没收过的是灰字加虚下划线，网上的图直接显示（加载不出来时留一块位置说一声），笔记文件夹里的图拖进来时没跟着来，留一块位置写「未找到图片：文件名」。PDF 一页一页往下看：每页和上面的标题一样宽，白纸靠一圈阴影从白块上显出来，外面不另垫灰底。没有作者的内容，头像的位置放一个方一点的图标块（和人的圆头像分开）。
6. **状态安静。** 处理中、失败、已拆解只用小点、小图标和浅色字表达，不抢正文；不转圈、不画骨架屏；未读不在条目上打点，只看列表上面「未读」筛选后面的数字。

只做浅色（见 docs/adr/0002）。正式版是 Swift 做的薄外框加一个网页（见 docs/adr/0009），长相和动法照这份文件。新原型是开工前的参考，停在定稿时的样子（三层玻璃、内容板、列表白块）；和这份文件不一样的地方，正式版照这份文件。

## 二、骨架：一层玻璃、一张纸，侧栏浮在纸上

- **底板**是整扇窗口，一层系统玻璃，由外框画（docs/adr/0009）。上面铺满一张**纸**（见下面「纸」）：侧栏、收藏各来源和知识库的列表、详情都直接画在这张纸上，没有内容板，列表也不垫白块（docs/adr/0008）。后面各节说到内容板、列表白块的地方是新原型的样子，正式版照这一节：列表直接写在纸上。
- **侧栏**是唯一浮起来的一块，离窗口边 8。它自己不铺底，只靠一圈细边（glass-edge）和一圈淡影子（sh-panel）从纸上浮起来，透出的桌面颜色和别处一样。侧栏收起后浮出来、盖在列表上时，用毛玻璃（glass-blur）糊住底下的字。
- 列表和详情之间一条细线，列表里选中的那一条垫灰底；这两样在每种纸色、窗口前台后台都要看得清。详情的字直接写在纸上，详情里吸顶的条（推文的回复栏、视频停在顶上的播放区）垫同一份纸面，PDF 每页是一张白纸浮在纸上。
- 设置和设计规范页也落在这张纸上：一组组浅灰**分组块**直接放在纸上（c-group，圆角 r-group，没有边框和阴影；照 Craft，只比底稍深一点），不再垫一整块白板；纸上的样子在真窗口里看过（第 23 张票，截图放进集中验收）。分组块里的按钮、下拉、输入框是白底带轻影（sh-control），灰上不叠灰（分组块那一层写 `data-surface="group"`，里面的次要按钮由按钮零件换成白底，悬停、按下照样有反馈）。每组的组标题 13 半粗、深色，下面紧跟一行灰色说明（先说清楚再给操作）；组下面的小字只留真要提醒的话（备份密码丢了打不开这种）；眼下用不上的一组整组变灰、点不了。每行写人认得的（名字、平台、用在几项），代号、网址这类配置收进编辑窗口；内容多的（打开前后的对比）收进「了解更多」。
- 要读的正文一律在纸上；玻璃只做外框和浮起来的东西。纸最透只到 75%，字总有一张纸垫着。
- 玻璃透出来的不只是桌面的颜色，还有明暗：系统的材质不会先把桌面拉到一样亮。真窗口里，后面是白的，玻璃是 #DEDBDA；后面是黑的（深色壁纸、深色的终端窗口），玻璃暗到 #8C8887；窗口在后台时变平成 #DDDAD9（量法和脚本在 `实验/纸调透/`）。所以纸不能太透，纸上的字照「后面是黑的」算，外观的网页检查照这三个颜色算对比度。
- 窗口不在前台时，系统把玻璃变平、不透；网页里跟着变的东西见令牌「窗口在后台」那一组，由外框告诉网页窗口在不在前台。
- 工具栏那一条是毛玻璃（照 Craft）：内容滚上去时从它底下过，半透明的纸面加一点模糊（bar-mix、bar-blur），字糊成一团团透出来，最下面 16 淡出、不是一刀切；内容没滚动时看不出来。一行一条的列表（推文、文章、文件、一起搜的结果）、图墙、每个来源的详情那一条不一样（界面整理第 02、03、05、06 张）：图多字多，透出来就花，所以几乎不透（bar-mix-flush），下面一条细线收住，不淡出；详情的那条线接到列表和详情中间的竖线上，评论区的标题停在它下面时两行算一条，线挪到标题下沿。GitHub 首页的输入框停在它下面时也是两行算一条，但一点不透（2026-12-25）：分类条正好从输入框底下过，透出来就是字叠着字。
- **纸**：整扇窗口共用一张纸，在设置「外观」里换。有哪几种纸写在一份名单里（新原型是 新原型/纸.js；以后借鉴 Craft 再加几种，加一种就在名单里加一行），每种纸是一个颜色或者从上往下的渐变，拉满都是整张不透的纸：白（默认）、米灰、淡蓝（顶上一点淡蓝，往下淡成白）。渐变里的每个颜色都要和单色的纸一样过下面灰字的对比度，所以淡蓝只能很淡。不做纹理（会乱），不做往下淡到透明的、不铺纸的（纸最透只到 75%，它们做不到），也不做和侧栏对颜色的（侧栏在网页里，和列表同一张纸）。
  选了纸可以拖**不透明度**，75%～100%（再透，窗口后面一暗，纸上的次要小字就看不清）：拉满是整张纸，往回拉透出底下的玻璃和桌面；每种纸各记各的，第一次用都是 100%，调过就记住；以前调到比 75% 还透的当 75%。拖的时候窗口自己跟着变，设置里不另放预览（2026-11-29 定）。默认白纸拉满，打开就是一扇不透的白窗口，玻璃感留给自己往回拉的人。
  只换底色，字和按钮的颜色不跟着变；纸透出玻璃时（往回拉过不透明度），纸上的次要小字（时间、条数、说明）再深一档（令牌区「纸透出玻璃」那一组，窗口上标 data-paper-see）：每种纸最透、窗口后面是黑的、字又在选中的那一行上，都过 4.5:1；纸拉满时还是原来那档灰。列表和详情之间的细线、选中的灰底都是在纸上压一层淡黑，纸调透以后和纸拉满时一样分得清（量下来选中的那一行和旁边差 1.15 倍，各种纸、各种背景都一样），不用改。详情里吸顶的条、盖在列表上的详情（窗口窄到一次只显示一栏时，带浮起来的影子）、工具栏毛玻璃底下那层都照同一份纸面画、钉在窗口上，纸透的时候也对得严丝合缝，看不出色带；底下的字也透不出来：纸透时吸顶的条把滚到底下的字糊到看不出（paper-veil），盖上来的详情滑完把底下的列表藏起来、一往回滑就露出来。以后再加吸顶、垫底色的东西，也照这份纸面画，不垫白、带上 paper-veil。
  选的纸和每种纸的不透明度记在后台的设置里（关掉再开还在，跟着资料库备份走）；网页里另记一份上回的样子，打开窗口先照它画，免得每回先闪一下白纸。有哪几种纸、最透到多少只写在网页那一份名单里（web/src/paper），后台只照原样记。为什么收藏也改成纸见 docs/adr/0004，为什么列表也直接写在纸上见 docs/adr/0008。

## 三、颜色

- **强调色**（c-accent）跟随系统强调色，原型默认 #0087FF（比系统蓝亮一点）；蓝色小字在白底上对比度约 3.55:1，低于 4.5:1，是看过以后定的取舍。一屏里强调色面积越小越好。
- **文字三级**：c-text 正文；c-text-2 次要信息（时间、条数、说明、侧栏分组标题这些要读的小字都用它，窗口里纸上的一律用 c-text-2-glass，纸往回拉过时它再深一档，都过 4.5:1）；c-text-3 只给占位字和禁用——它在白底上只有约 2.2:1，要读的字不能用。图标平时是 c-icon，悬停、选中时换成主文字色；侧栏导航（知识库、各来源）的图标是强调色，选中也不变，窗口在后台时变灰（和访达一样）。正文不用纯黑。
- **选中和悬停**：全应用同一种灰色圆角块——悬停 c-hover，选中 c-select（焦点在这一栏时），焦点在别的栏时退成 c-select-quiet；行和卡片按下的那一刻就换成选中的灰块，不等松手（和访达一样；按的是行里的小按钮时不算）。不画彩色圈、不铺彩色底、不加投影。右键没选中的那条不算选中：选中不变，只在它灰块的位置画一圈 2 像素的强调色框（和访达、邮件一样），菜单关掉就没。行的灰块（侧栏的行、列表的行）上下各缩进 row-gap-y、行高不变，挨着的两行都有灰块时中间留一道缝，看得出是两行；多选时连着选中的几行连成一整块（只有上下两头是圆角，和访达、邮件一样），一眼看得出选了哪一段；列表行的灰块左右各缩进 8。
- **图墙不垫灰底块**（小红书、小绿书、Instagram、抖音、哔哩哔哩、YouTube、本机视频；界面整理第 06 张）：选中是图外面一圈 card-ring 粗的主文字色，和图之间隔一道一样宽的缝；焦点在别的栏时退成图标灰，右键没选中的那张是强调色。指到时图轻轻放大，右上角一颗玻璃胶囊：标星、放进分类、更多（和一行一条的列表同一组）；标过星的平时角上一颗小金星。
  所有图墙同一种卡片：图、标题（15 不加粗，最多两行）、谁和什么时候（13 灰，本机的写类型和大小，时间齐到图的右边）；点赞数、分类在详情里看。都铺满这一栏，左右离边 row-x，列缝 16、行缝 24；图文的错开排，视频、GitHub 的一排排对齐。GitHub 的卡片多一行，写法见上面第 5 条，首页的列缝、行缝见下面「GitHub 的首页」。拖进来的图片不用这种卡片，是只有图的一面墙（见上面第 5 条）。视频封面裁满 16:9 那一格，只有自己拖进来的竖拍视频整幅露出、两侧留底色。一张图都没有的（哔哩哔哩的纯文字动态）：图那一块照样大，浅灰底上靠左下写它的字（15，最多四行，离边 16），底下不再写标题；指到时底色深一档。
- **一行一条的列表是通栏直角的**（推文、公众号、Reddit、网页、文件、全部来源一起搜的结果，同一副骨架：头像在左，右边从上到下是名字和时间、最要紧的那句、其余的、图；2026-12-22 用户定，照 X 的时间线：「用分隔线分开，不要搞圆角的鼠标经过状态。用直角」）：条和条之间一条细线，悬停 c-row-hover、选中 c-row-select（焦点在别的栏时 c-row-select-quiet），灰底直角、铺到这一栏的左右两边，右边正好顶到和详情之间的竖线；一整栏宽的灰比圆角块浅一档才不扎眼。细线一直在，灰底正好从一条线铺到下一条线；作者页的横幅和底线也铺到两边。窗口宽、没开详情时收成居中的一栏，左右各一条竖线（sh-line-sides），灰底和细线只到这两条线。侧栏、卡片、别的列表照上一条；拖起来的那一条还是一张圆角卡片。
- **分隔线**只用 0.5 像素（Retina 上一个物理像素）的 c-hairline，左右缩进到内容线；画法只用两种：整条边用 box-shadow 的 0.5 内阴影，两头缩进的用 1 高、上半透明的背景条——不用 0.5 的高、宽、边框（有的位置画不出来、有的画成两倍粗，提交前检查会拦）；悬停和选中的那一行，上下两条线藏掉，不出现「灰块、一条缝、一条线」（一行一条的列表是通栏的，线一直在，见上一条）。能用留白分开就不用线，能用一条线就不用色块。
- **语义色**只用在小点和小图标上：完成绿、提醒橙、失败红、星标金；危险按钮是淡红底红字。
- **来源原色**只在内容内部：推文里的链接、@ 和话题用 X 的链接蓝，小红书翻页点用小红书红。
- 压在图片上的字（张数、时长）是深色半透明底白字（c-scrim）；看大图、看视频铺满窗口时是更深的底（c-viewer）。

- **知识库的绿**（c-kb-*）只在知识库里：线和叶子照新旧分档，最近更新的写成字时用深一档的绿（c-kb-green-text，白底上过 4.5:1）。颜色不单独表意：新旧同时写着日期，有争议、有误同时写着字。

## 四、字

- 九档字号，见令牌区「字号」：11 小标注、12 说明、13 界面（macOS 标准）、15 正文（列表和详情一样大）、17 大字输入行和工具栏标题、20 标题，外加半粗的几档和等宽。同一层级的文字只用一种字号和颜色。
- 设置页右边的内容区（组标题、行、说明、里面的按钮和下拉）整体大一号：界面字 14、说明 13（令牌区「设置页的字」）；设置的侧栏和别的页照常。外接的 1 倍屏上，满页 12、13 号的小字太小（2026-11-26 用户定）。
- 字照 Mac 默认的画法画，和访达、Craft 一样粗细，不把字画细（不写 `-webkit-font-smoothing: antialiased`）：画细了，1 倍的外接屏上 12、13 号的小字发虚。
- 一律系统字体，标题也是。点开以后的标题（推文里的长文、Reddit、网页、公众号正文、笔记、视频、文件、知识库条目）全是 20 半粗（type-title），
  正文里的小标题 17、再下一级 15，都是半粗（2026-12-22 用户定「一切就是和谐统一」，以前长文和知识库是 30 的衬线大字）。
- 中文标题只在标点和空格处折行，再做均衡折行，不把一个词拆到两行；正文按自然折行处理孤字。
- 数字一律等宽（计数、时间、进度）。
- 写法统一：快捷键的修饰键按 ⌃⌥⇧⌘ 的顺序写（⇧⌘↩），键帽里只放键，「或」「按住」写在键帽外面；中文和英文字母之间空一格（「X 的废纸篓」「在 X 上点」）；数量、大小、时长的数字和后面的字之间空一格（「50 张」「285 MB」「2 分钟」），日期里不空（「10月18日」）；日期今年的写「10月18日」、往年的写「2025年10月18日」，列表里一天以内写「几分钟前」「几小时前」，不写「2026-10-18」。

## 五、间距与对齐

- 间距只取间距档：4、8、12、16、20、24、32、48；2 和 6 只在零件内部微调。
- 每个白块只有两条竖线，左右对称：**内容线**（离白块边 28，设置和设计页 32）和**选中块线**（离白块边 8）。头像、标题、正文、图片的左边贴内容线，最右边的文字、图标的笔画、卡片的右边也贴内容线；悬停和选中的灰块、搜索框贴选中块线。
- 对齐按看得见的边算：图标按笔画、文字按字形，不按按钮的点击范围；上下留白也一样。
- **列表的开头**：每个列表最上面的第一样东西（第一条的灰块顶边、作者页的横幅、废纸篓那行说明、搜索结果的第一组、作者目录的筛选框）离白块顶都是 12（list-top），所有来源一样；用键盘、时间轴把某一条滚进来时，它也停在这个位置。一行一条的列表是通栏的，第一条、作者页的横幅直接贴着工具栏下面那条细线，滚进来也停在那条线下；「要不要找一找」也是通栏的一条，同样贴着它；上面有一行说明的（废纸篓、归档、搜索只搜到比较接近的）还是离 12，说明和第一条之间也是一条通栏的细线。
- **详情的开头和左边列表对齐**：读的一组（X、Reddit、公众号、网页、文件、知识库）正文第一行离详情顶 28，和列表第一条的头像顶对齐（X 的列表第一条贴着工具栏那条线，所以推文详情的头像离顶 20）；看的一组（小红书、Instagram、视频这些）第一张图、播放区离详情顶 20，和左边封面网格第一排的图对齐。
- **工具栏**放在各自那块白的顶上（照 Craft：列表的按钮在列表那块里、详情的在详情那块里，一眼看得出管哪块；不放在白块外面的玻璃上），那一条高 54，按钮 38 高。标题贴内容的左线、按钮组贴内容的右线；窗口按钮占住左边时（侧栏收起、铺满阅读）标题和按钮让到它们右边；侧栏收起又开着详情时列表最窄，右边的按钮也贴着白块边、只留 12，把地方留给标题。下面说的「离白块顶」「离详情顶」都从工具栏那一条下面算起。

## 六、圆角、阴影、浮起来的东西

- 圆角：键帽和勾选框 4，行和灰块 8，菜单、浮层、图片 12，白块 16，设置的分组块 18，按钮和胶囊全圆（照 Craft 量的）。套在一起的圆角同心（外面的 = 里面的 + 间距）：窗口 26（系统画的）套侧栏那块板 18、离边 8，板再套里面的灰块 10、离边 8。
- 阴影分档，见令牌区「阴影」：玻璃上的白按钮最轻、贴身；白块很柔；菜单、提示条明显浮起；确认框和弹出窗口最重；拖动中的卡片介于两者之间；PDF 的每一页比白块深一档才看得出纸边。
- 默认是平的，靠留白和发丝线分层。浮起来的只有：菜单、小面板、悬停说明、提示条、滚动时浮出的日期、弹出窗口、确认框、拖动中的卡片、盖上来的详情。浮起来的玻璃（glass-float）把后面糊掉。

## 七、图标

- 一律用苹果的 SF Symbols，原样导出成矢量（`swift 工具/导出图标.swift`，名单在 `工具/图标名单.tsv`，每次导出都和系统画的逐像素比对）。按系统的点号分四档：11 行里的小按钮、13 侧栏菜单列表、15 工具栏、22 只给空状态和确认框。
- 只有平台标志（X、小红书这些）自己画，按系统图标的粗细和视觉大小校过。不用 emoji 当图标。
- 图标分两份（待定第 32 张，2026-12-05 用户看过小样）：界面自己用的（按钮、菜单、侧栏的来源，`工具/图标名单.tsv`）和给用户的分类挑的（`工具/分类图标名单.tsv`，三百多个，按吃喝、出行、学习这样分组，每个写几个中文关键词）。两份同一套灰色线条，同一个导出脚本，分开放，界面那份不给分类用。
  - **自动配**：分类没自己挑过时，照名字里有哪个关键词配哪个图标（词长的优先，「教程」「工具」这种泛词排后面；英文词要整个词对上），一个都对不上用标签。不用 AI、不联网，网页现算、不存，所以改名跟着变，名单加了词以前的分类也跟着准。
  - **自己挑**：分类右键或「⋯」里「更换图标」，贴着那一行开一块八列的格子：顶上搜索框（搜的就是关键词），没打字时先一行「推荐」再按组排全部；现在用的是强调色垫淡强调色底；格子上下还有没露出来的那一边淡出一截。点一个或 ↩ 换上，Esc 不换；自己挑过的底下多「恢复自动选择」。挑的名字存进资料库，改名不动它；名单里删掉了的当作没挑过。
  - 收藏原因没有图标，只写字。用到分类的地方一律画它自己的图标：侧栏、放进分类的小面板、⌘K、搜索条件和详情里的分类胶囊、拖到分类上时卡片下面那句提示。画出来最宽不超过侧栏图标那一列（lead-w），更宽的（山、拼图、自行车……）整个按比例缩小，名字才对得齐。

## 八、零件

零件在正式版网页的 `web/src/parts/`（照新原型的 `样式-零件.css`、`样式-浮层.css` 写的），页面只拼零件、不另做一种；设计规范页（`web/design.html`，只在检查里打开）摆着每个零件的各种状态。每个零件做齐适用的状态：默认、悬停、按下、选中、禁用、在做、空、出错。在做的按钮图标换成呼吸的小点，点了不算。用键盘挪到的按钮、开关、分段切换外面一圈 c-focus（鼠标点的不画）；字就是按钮的（没有边也没有底），那一圈照样是圆角的、离字至少 2，不压着笔画；能点的地方不小于 hit-min，看着比它小的按钮，点的范围也撑到它。

- **按钮七种**：① 玻璃上的白色圆按钮（38）；② 几个圆按钮装进一颗白胶囊（图标胶囊组，两组管不同的事时中间一条竖分隔）；③ 白胶囊里写字（可以带图标、头像，作者胶囊就是它）；④ 分段切换（白胶囊，选中的那一格垫灰色小胶囊、换选中时滑过去；白块里面用的是灰底、选中格是白的；格子的字后面可以跟一个浅灰的等宽数字，列表右上角写「未读 3」，没有不写 0）；⑤ 行里的小按钮（只有图标，悬停出浅灰圆）；⑥ 主要、次要按钮（胶囊形 13 号字，主要是强调色底白字、次要是浅灰底黑字）；⑦ 危险按钮（淡红底红字）。另有白块上写成一段字的按钮（「查看」）：强调色字，不垫底；点了交给浏览器打开的（「打开原帖」）是同一个样子的链接。
- **胶囊两种**：标签胶囊（分类、搜索条件、「＋ 标签」，浅灰底高 24，左边可带头像或图标、右边可带 ×；详情里 AI 放的分类，名字和 × 中间多一颗一样大的小标记「✦」，点了确认、标记就没了；AI 拿不准的不垫底、描一圈虚线、字淡一档，写「可能是 AI 工具」，点名字放进去，× 是「不是」）；数字胶囊（白底上浅灰底灰字，压在图片上深色半透明底白字）。侧栏和列表行里的数字不包胶囊，只写淡字。
- **输入框四种**：搜索框和表单框一样高 30，放在玻璃上用白底、放在白块上用浅灰底，聚焦时一律白底加一条细边，不要彩色光圈；能写几行的表单框（`TextArea`）照表单框的底和边，高照行数定、写多了在里面滚，回车是换行；⌘K 顶上那一行是没有框的大字输入行；下拉选择是胶囊、右边上下箭头（白块上浅灰底，设置的灰色分组块里白底），还没选时里面写灰字，和输入框的占位字一样。开关照 Mac 的样子，开着是强调色。
- **分类说明的小面板**（快速决策和技能第 05 张用户选的做法：右键「分类说明」，贴着那一行弹出来）：比放进分类的那块宽四分之一；第一行「分类说明」后面灰字写分类名，中间五行高的框（白底），下面一句灰字、「取消」「完成」。标题、框里的字、灰字左边在一条竖线上，按钮和框右边对齐。一打开光标就在框里、停在写过的末尾；点别处、⌘↩ 和「完成」一样存，「取消」、Esc 不存；只剩 50 个字以内时灰字换成还能写几个。
- **起名、改名的小面板**（公用零件 `NamePanel`：知识树的主干、分支、主题，知识库第 10 张；提示词的题目、新分类，提示词第 06 张）：和放进分类的那块一样宽；第一行写在做什么，后面灰字写原来的名字，新起的不写；中间一个框（白底），右下「取消」「保存」。标题和框里的字左边在一条竖线上，按钮和框右边对齐。一打开原来的名字就选中；点别处、↩ 和「保存」一样存，「取消」、Esc 不存；没存成面板不关、字留着。
- **首字方块**（公用零件 `LetterBadge`）：没有图标的东西，前面放它名字的头一个字：淡绿底、深绿的衬线粗字，边长 kb-face-w；工具条目页的题目前面用大的那一档。
- **行**：侧栏和分类树 30 高；菜单项 26；设置里一行 44，带一行说明的 60（分组块上下各多留 8，组与组隔 32、组标题到块 12，宁松勿紧）；属性表、浮层里的一行 40。
- **横着滑的一格**（公用类 `part-fade-x`）：详情最底下的标签和总评、原文里的表，放不下时在自己那一格里左右滑，滑得动的那一头淡出 24，放得下时两头都是实的；不露滚动条。
- **竖着滑的一格**（公用类 `part-fade-y`）：收藏底下那块小面板里的几段，放不下时自己上下滑，滑得动的那一头淡出 32，不把一行字齐腰切断；放得下时两头都是实的。
- **滑块**（设置里的图片清晰度）：轨道 slider-track 粗，走过的一段强调色；白圆钮 slider-knob 大，两头的小字写这一头是什么意思；拖的时候数字每一帧跟着变，松手或键盘挪一格才存。设置里资料库占的空间画成一条 h-store-bar 高的分段条；大的资料库数一遍要几分钟，后台在重数时先画上回数的，分段条下面一行小字写「3分钟前的结果，正在重新计算」，数完换成新的、那一行不见（第 1 段第 46 张）。「统计」的占用空间用同一种分段条，照小样分六段：蓝的是你存的（视频 c-store-items、图片 c-store-database、正文 c-store-cache），灰的是 himind 自己用的（本地模型 c-store-models、语义搜索索引 c-store-index、数据库和其他 c-store-other）；名字和大小三个一行，最下面一行左边小字写什么时候算的，右边一个小号「重新计算」（统计页第 04 张）。
- **统计**（设置「统计」，统计页第 01 张，2026-12-05 用户看过小样定的）：只读的数一律等宽数字。一排大数字（小字写是什么、下面大字写数，几格等分一行）；最近 30 天一天一根小柱子（宽 stat-bar-w、整排高 h-stat-chart，最多的那天顶满，头一根、最后一根贴着字的左右边；鼠标停上去别的变淡、写哪天几条）；数字表的每列宽 stat-col，表头和数字都靠右，「全部」那列用深字、0 用最淡的字；作者那一行头像后面写名字，和上面表里的来源名从同一条线开始，右边一根 stat-meter-w 宽、h-stat-meter 高的细条照第一位顶满。「AI 处理」「知识库」两组照设置平常的一行一行写：右边是准数，下面的灰字只写个大概（「约 120 万字」），这一样还没有就不写那行灰字；知识库一次都没拆过时没有这一组。还没读到、读不到时数写「—」，不写 0。
- **勾选框** 16，不单独放：要勾的地方一律用「整行是一个勾」（公用零件 `CheckRow`）——左边勾选框、后面写这一行是什么，点这一行哪里都算、空格能勾，禁用时变淡点不动；弹出窗口和表单里的一行带圆角、悬停浅灰；一行里要并排勾几样的（设置里一个来源的「图片」「视频」）用 `kind="inline"`，只占勾和字那么宽；**状态小点**：处理中呼吸，排着队是灰点，失败是红点加「重试」，完成就消失；**状态标记**（设置里有状态的行左边，公用零件 `StatusMark`；待定第 35 张，2026-11-28 用户定设置里不放方块图标）：做完是绿勾，在做是强调色的进度圈（知道几成时，它就是这一行的进度条）或呼吸的小点，停着、要留意是黄点，失败是红点，还没开始是灰点；没有状态的行左边什么都不放；**空状态**：一个灰图标、一句说明、下一步怎么做，整页出错也用它；上面那个浅灰圆底的大图标是公用零件 `IconBadge`，第一次打开那一屏也用它；**头像**：照片是圆的，没照片用低饱和的单字头像，没有作者放方一点的图标块。头像只用五档：一行小字旁 20，工具栏里 38，名字加 @账号两行 40，作者卡 56，作者主页 88。
- **菜单**自己画，不用系统的（见 docs/adr/0003）：玻璃浮层，项 26 高；有下一级的项右边写现在选的是什么（装在小胶囊里），再跟一个小箭头；短的补充（「约 18 MB」）也写在同一行右边，不换行，只有整句的说明才写第二行；几样短的（倍速、清晰度）在一行里用小胶囊直接挑，几行的胶囊一样宽、上下对齐，挑了菜单不关；悬停是灰块。右键菜单、「更多」、设置里的下拉都是它。详情里点右键（待定第 48 张，2026-11-28 用户定）：没选中字的地方出这一条的菜单，和右上角「更多」、列表里的右键一模一样；点在图上，最前面多「查看大图」「存储原尺寸图片 ▸ WebP / PNG」（动图是「存储为 MP4」，原网站拿不到了的只有「查看大图」），点在视频上多「下载视频 ▸」各档（和播放器「⋯」里的一样），和这一条的菜单隔一条线；选中的字上、链接上照旧是系统的（拷贝、查询、打开链接）。
- **悬停说明**：深灰小条（c-tip-bg），出在按钮正下方居中，下面放不下就放上方；快捷键用更淡的字写在后面（「标星　S」）。停一会儿才出，出过一个后挪到旁边的按钮马上换过去；按下鼠标、滚动、按键时立刻收起。不用系统自带的（要等一秒多）；整块区域上的说明保留系统的慢提示，免得鼠标划过到处冒。
- **提示条**：右下角一条玻璃浮条，说做成了什么；能撤销的带「撤销」，结果不在眼前的带「查看」。4 秒左右自己收起，鼠标停在上面时不收（离开后接着数，至少再留 1.5 秒）；多条往上叠、新的在最下面，最多留三条。底下的框伸到它那儿时，抬到框上面，隔 12。不抢焦点，读屏软件会念。
- **确认框**：只有做了回不去的用它：「彻底删除」（从废纸篓永久删掉、清空废纸篓），和关掉下载时删除已经下好的媒体；红色的按钮。样子是「靠左的宽框」（待定第 35 张，2026-11-28 用户看了三个方向的小样定的，并定了不放图标）：标题靠左，一句话说要你决定什么；数字和要点放进一块灰底的几行（公用零件 `Facts`，左边灰字写是什么、右边写数；要列出是哪几条时接在要点下面，隔一道细线，一条一行、行间不再隔线，左边黑字写是哪一条、太长截掉写「…」悬停看全名，右边灰字写它是什么，和上面的字左右对齐，没列完的最后一行灰字写「还有 2 条」，备份整理第 11 张）；下面补充最多一句后果；按钮靠右，取消在左、确认在右，确认的那个写动作（「彻底删除」「删除并释放 2.1 GB」）。一打开焦点在红色的那个上（和访达一样 ↩ 就删）；默认答案是「不」的（删掉已经下好的，默认「留着」）焦点在另一个上。Tab 只在两个按钮之间换，Esc 取消；开着时别的快捷键不算、页面滚不动，点背后压暗的地方不关。
- **选择框**：样子、按键和确认框一样，确认的按钮换成强调色（不是红的）：改了设置要花时间、空间，两样都行、得选一个时用（打开下载时以前未保存的「以后再说 / 开始下载」）。按钮上的字写选项本身，不写「确定」「是」。
- **弹出窗口**（入库清单）：照 Mac 的 sheet，从窗口顶部滑下来，背后压暗；页头只写标题，不放图标（待定第 35 张）。中间能滚时看得出还有东西：滚过了开头，页头下沿一根细线；下面还有，按钮那一排上沿一根细线，到底就没了。本地模型的「了解更多」（待定第 35 张第三块，方向二）：一句话说能做什么；四格浅灰底的要点，每格一个短标题、一句说明，不放图标；三个数字（数字在上、说明在下，细线隔开）；其余收进「详细信息」；按钮「以后再说」「下载并开启」，下好了是「完成」，能删的在左边。**展开收起**（公用零件 `Disclosure`）：强调色的字加小箭头，收着朝右、展开朝下，空格开合；弹出窗口里按 ↩ 照旧是蓝色那颗。
- **快捷键里的键**（设置「快捷键」，待定第 40 张；2026-11-30 用户看过小样）：一颗键一个键帽，正方形，圆角 r-key，键和键之间空 sp-4，字在正中（↩、⌃、方括号的墨迹不在字框正中，画的时候挪回来）。能改的白底带轻影，悬停、按下盖一层灰；固定的只描一圈细边。点一下变成强调色描边的一格「请按下新的快捷键」，按住的修饰键当场显示；撞了别的操作、不能用，都在同一行里键的左边说，按钮也在这一行。**不管哪一步，行高和下面的行一像素都不动**；窄到放不下就照先后收掉次要的字，不折行。改过的左边露出「恢复默认」；替换、全部恢复默认都能在提示条里撤销。

## 九、动效与反馈

- 规则：**位置变了、出现或消失的东西必须动；只是颜色或文字变了的，不动。**
- 三种动法：
  - 布局：0.46 秒，临界阻尼的弹簧（起步柔和、不回弹，前 0.1 秒只走约三成）——详情滑入滑出、侧栏收起、列表让位、卡片重排、删行合拢；详情移动时左边缘带一层淡影。
  - 控件：0.24 秒，带一点点回弹——分段切换的小胶囊、开关、菜单出现、拖动卡片落下。
  - 庆祝：0.42 秒，轻弹一下——标星、放进分类、入库完成。
- 辅助：换内容 0.18 秒（按上下方向淡入淡出），悬停 0.12 秒。
- 所有动效都能中途打断；系统开了「减少动态效果」时，位移一律改成淡入淡出、整体变快。
- 图片第一次加载出来时淡入；同一张图再次出现不再淡入。
- 不做：首屏逐条入场、视差、超过 0.5 秒的动画、有回弹的布局动画、转圈。
- **反馈三档**：眼前看得见的变化（标星、放进分类）就在那颗按钮上轻弹一下，不另说；结果不在眼前的（入库、拖到别的分类、移到废纸篓、复制路径）右下角出提示条，能撤销的带「撤销」，能去看的带「查看」；只有做了回不去的（永久删除、删掉已经下好的媒体）弹确认框，改了设置得选一下的（补不补）弹选择框。删除和移到废纸篓立即生效，不先问；⌘Z 也能撤销。

## 十、布局

- 三层：侧栏 | 列表 | 详情。侧栏一栏装下全部导航：最上面是知识库（只有一个，放在收藏上面，收藏的来源越来越多也不会把它挤下去），紧跟着是「提示词」（提示词第 02 张；点开是自己的一页，没有右边的详情，侧栏下面那一栏列三类和正看着的这一类的各组，最下面是它自己的废纸篓），GitHub 在它底下也自成一行（2026-12-23 用户看过小样定的；和别的来源一样，收进第一个才出现；还没有时从「开始使用」的「收藏 GitHub 星标」过去，正看着它就列出来），再下面是收藏的来源：一个来源一格，图标在上、名字在下，一排四格，格子两边和下面各行对齐，正看着的那一格垫浅灰（一共几条、⌘ 几写在悬停说明里，未读几条写在列表上面「未读」后面；只列收过东西的来源，收进第一条时那一格才出现，没收过的不留空位；有哪些来源、什么顺序、各叫什么都写在 来源.js 那一份名单里；平台各占一个来源，英文名的在上、中文名的在下：X、Reddit、Instagram、YouTube、公众号、小红书、抖音、哔哩哔哩，小众平台算网页；最后四个不按平台分：视频是自己拖进来的视频文件，图片是拖进来的图片，网页是插件收的普通网页，文件是拖进来的 PDF 和 MD），紧接着是选中来源的全部、尚未归类、分类、作者、废纸篓（「尚未归类」在「全部推文」下面、分类上面，列这个来源里一个分类都没进的，右边是还剩几条；它不是一个真的分类，不能改名、删掉、拖东西进去，在里面放进分类的那一条马上离开列表、选中挪到下一条，提示条带撤销，处理完写「已全部归类」）；这一栏右边的数字平时收着，只有「全部」「尚未归类」和正看着的那一行一直写着，鼠标到了这一栏、用键盘在里面挪、拖着东西时才都出来；底部是「开始使用」清单（第一次打开以后还能设的几件，做完几件写几件、点开一件一行，能关掉）、正在进行的任务和设置。作者那几行没有小标题：头像和最后一行「全部作者」已经说明白了；公众号叫「全部公众号」，网页没有可靠的作者，按网站分，叫「全部网站」。
- 侧栏可以收起（⌥⌘S）；收起后「显示侧栏」挪到列表工具栏左边、紧挨窗口按钮，内容板左边照样离窗口边 8。窗口按钮整个窗口只有一份、钉在左上角：侧栏收起展开、浮出来、详情盖上来退回去、铺满阅读时都不动，滑动的东西从它底下过去。收起时侧栏可以浮出来盖在列表上：鼠标在窗口最左边停一下、点「显示侧栏」却放不下（开着详情、窗口不够宽）、拖动东西时；鼠标往右离开它、点了别处、选了一项、按 Esc 就收回（离没离开看鼠标横着到了哪，侧栏左边那条缝也算侧栏）；浮出、收回都是整块从窗口左边外面滑进滑出，收回时列表不动。按 Esc 收回后鼠标要离开最左边再回来才会再浮出。
- 没开详情时右边那一栏也有最窄：列表不窄过 list-min-w，设置不窄过 settings-min-w。窗口窄到侧栏开着放不下，侧栏自己收起，宽回来再出来；这时点「显示侧栏」，侧栏浮在上面，选了一项就收回（待定第 77 张，2026-12-05 用户定：先定设置页，再定列表页一样）。
- 详情从右侧打开。开着详情时列表白块是阅读的最佳宽度，窗口怎么拉都不动：
  - 列表白块 648：推文那一栏 600（和 X 官网一样宽，一行约 32 个汉字），两边各留 24；详情吃掉剩下的全部；
  - 窗口变窄：先缩详情（到 460），再收起侧栏，列表始终不缩；两栏都放不下时一次只显示一栏——列表铺满，点开一条详情从右边推进来铺满（从窗口最左边铺到最右边，左边不留边，正文在窗口正中；2026-12-05 用户定），关掉回到列表；不把列表压窄，也不让详情只盖一半、把列表的字拦腰挡住；窗口变宽时反过来；
  - 公众号原版也像推文（2026-12-16 用户定，公众号这条线第 22 张；12-03 定的「详情就是原版那么宽、多出来的给列表」是理解偏了）：列表 648 不动，详情吃掉剩下的，原版还是原版那么宽（detail-page-w）、停在详情正中，两边留白；窗口变窄时先让掉详情比原版多出来的，再缩列表（到 list-page-min-w；侧栏收起时左边还要放红绿灯和「显示侧栏」，再宽出那一截，工具栏照样放得下）保住原版，再收起侧栏，还不够才缩原版（到 460，原版照微信自己的样式重排），再不够一次只显示一栏；分隔线照样能拖（2026-12-09 用户定，和推文一样）：拖的是列表多宽、单独记，在别的来源拖过的宽度这里不管——拖窄了列表，详情更宽、原版在中间；拖宽了列表，原版照微信自己的样式重排（最窄 460），窗口变窄时保住的是拖出来的那么宽、不弹回原版那么宽；列表最窄 list-page-min-w；双击回到列表 648。详情工具栏的标题和按钮照微信正文的边，两边各让 20（原版那一栏比原版宽时跟着原版的边）。全部来源一起的列表里点开公众号照上一条分，上下换一条时分界不跳；
  - Reddit 帖子的详情也这么分（2026-12-17 用户选「宽一点」，Reddit这条线第 02 张）：详情保住 detail-page-w，窗口变窄时先缩列表（到 list-page-min-w）；正文照读的一组排（详情只有 680 时照上面那条两边各留 28，正文 624）；分隔线、双击照上一条；
  - GitHub 反过来，墙是主角（2026-12-27 用户给图定的）：详情就 detail-project-w 那么宽，窗口多宽多出来的都给墙，点开一个项目封面还是大大的；窗口变窄时先缩墙（到 648），再缩详情（到 460），再收起侧栏，和推文在同一个地方跨过去；侧栏收了宽出来的也给墙。分隔线单独记，拖出来的是详情多宽，窗口再宽它也不动；双击回到默认；
  - 拖窗口边缘时宽度每一帧直接跟手，只有跨过分界的那一下放动画：收起侧栏时侧栏整块往左滑出窗口、列表跟着它的右边走、详情变宽补上（展开反过来）；变成一栏时详情的左边缘往左滑、盖住列表直到铺满，变回两栏时详情往右退、露出列表。放的动画都和窗口宽度无关；拖到一半又拖回去，就从当时的位置往回滑；
  - 侧栏收起和展开是整块滑出滑进，不从右边剪掉、不淡出；
  - 1440 宽（13 寸）时侧栏、列表 648、详情同时可见（公众号原版：侧栏、列表 456、详情 680）；
  - 分隔线可拖（拖宽的那截在窗口变窄时先让掉），双击恢复 648；⇧⌘↩ 铺满窗口阅读：侧栏和列表让开，整张纸都是详情的（从窗口最左边铺到最右边），文章正文排成在窗口正中的一栏；带目录的长文（知识库条目、MD）目录摆在正文左边，PDF 每页还是原来那么宽。
- 公众号列表放不放封面，在设置「外观」的「公众号列表」里二选一（2026-12-05 用户拿微信「订阅号消息」的截图要的，看过小样定了只放在设置里；2026-12-22 界面整理后两种都是文章那一行）：
  列表（默认）只有标题和摘要；大图是封面占满一栏、放在字下面，照原图的比例。只有公众号能选，Reddit、网页有图就放。选的记在后台的设置里，网页另记一份，打开先照它画、不闪。
- 详情的正文只有两档宽，同一种内容一样宽、左边对齐在同一条线上：读的一组（X、Reddit、公众号、网页、文件、知识库）640，看的一组（小红书、Instagram、抖音、哔哩哔哩、YouTube、视频）720。分栏和铺满一样宽；详情比这窄时正文占满详情、两边各留 28（13 寸收起侧栏时详情 752，看的一组就是 696）。字少的文档也是这么宽，不按字数收窄。这几档都写在令牌区，改一处全部跟着变。
- 公众号原版（公众号这条线第 03 张）放在详情里的一个框里：框横跨 detail-page-w（微信正文 640，两边是原版自己的 20），和原版一样高、跟着详情一起滚；
  整个详情的底色跟着文章标题背后的颜色，一直盖到分隔线；太深的不跟（纸上的次要文字在上面对比不到 4.5:1 的），照窗口的纸，因为 himind 自己的字只有深色。
  原版上面有要说的才多一行次要文字，左边和文章标题对齐：没存下原版写「未保存原版，当前显示正文」（正文也没有写「未保存原版和正文」），付费文章写「付费文章，仅保存了试读部分」，后面带一个「打开原文」；没有要说的不占地方。
  没有原版时看正文：标题、「公众号 · 时间」照文件详情的写法，左右和工具栏对齐。
- 普通网页的原版（网页这条线第 03 张，2026-12-21 用户定「先看原版」）：工具栏右边那组按钮前面一个切换「原版 | 正文」，每次点开都先放原版；没存下原版的没有切换，看正文。
  - 框横跨整个详情，左边贴着分隔线、右边到窗口边，不留白，和网页一样高、跟着详情一起滚，还没处理完的下面 32 接处理那一行（读的那一栏宽、居中）；铺满窗口时照窗口那么宽排。
  - 网页自己不会变窄、比详情宽的，整个等比缩小到放得下，不切掉右边。
  - 工具栏的按钮贴着详情两边（两边各让 detail-gutter），切到正文也不挪：切换那颗一直在鼠标底下。
  - 网页钉在屏幕上的东西：顶栏照第一屏定住，不跟着滚；横在底上的（隐私说明）挪到整页最后；盖满整屏的弹窗收掉；占满一屏的开头还是存的时候那么高。补不到的图留着位置、不画裂开的图标。
  - 没存下原版的，正文标题下面一行次要文字说为什么（「此网页过大（超过 60 MB），未保存原版」「Chrome 未能打包此网页，未保存原版」，说不出的写「未保存原版」），后面带「打开原文」；没认出正文的那一句在它下面。
  微信的小部件（视频、视频号这些）比地方宽时整个等比缩小，点了在浏览器里打开原文；框里的链接也在浏览器里打开。
  正文里的图点了看大图（和别处一样，几张一起翻，从点的那张在窗口里的位置放大出来、关掉缩回去），鼠标移上去是放大镜；只算存进资料库、显示出来至少 80×80 的图，小图标、分隔线、表情不算，带链接的（点了去链接）、小部件里的（点了去原文）不算，只记了原地址、还没下载的先不算。
- 普通网页的详情（网页这条线第 02 张）：开头和 Reddit 帖子一样是作者那一行和大标题：网站图标、网站名（点了去这个网站的页）· 写文章的人 · 发布于哪天 · 收藏于哪天 · 约几分钟读完，网页没写的不写；
  下面照 MD 排存下来的正文，还没处理完的再下面是处理那一行。没认出正文的（看板、应用这类），正文上面一行次要文字「未识别出正文，当前显示整页可见的文字」。
- 网站的图标（SiteIcon）：普通网页没有作者头像，列表、详情、工具栏里那个位置放网站自己的图标，方一点（r-xs）、和人的圆头像分开；没有的放地球，两种占一样大的一格（avatar-xs），后面的字对得齐。
- Reddit 帖子的详情（Reddit这条线第 02 张，样子是第 01 张用户选的 A：先放原帖和评论，外文点「翻译」）：开头是作者那一行和大标题（作者那一行写版块 · 收藏于哪天 · 约几分钟读完，下面大标题）；
  帖子标签是一颗灰胶囊（h-tag 高）；图和视频在标题和原帖之间：一张、视频照推文排，几张一次翻一张（图框照第一张的比例、最高和宽一样，竖图整张放进去，翻页点 c-reddit-orange）；
  原帖照 MD 排；链接帖下面一行它指向的网址（强调色，前面链接图标）；再下面「翻译」、数字那一行（发帖那天 · 赞 · 赞同比例 · 评论，和推文的那一行一个样子）、处理那一行、视频的文字稿（视频在原处放，文字稿只亮不跟着滚）；
  评论区和推文的一样（顶上那一条停在工具栏下面、删评论、「仅保留楼主」），回复一层层往右缩 头像一半 + 16，有回复的那条从头像正中往下拉一条 c-reddit-line 细线到这一串最下面；
  楼主回的标「楼主」（推文「作者补充」那颗小标）；名字后面不写 @账号；每条下面是赞数，前面是朝上的箭头；页面上没展开的回复写一行灰字「还有 N 条回复，存的时候页面上没展开」，和回复的字对齐。
- GitHub 的首页（GitHub这条线第 11 张，2026-12-25 用户定「HiGitHub 有的整套做进来」，样子照它、用 himind 的令牌）：从上到下四样，左右都和标题对齐，差不到一个像素。
  大输入框（高 home-find-h，字 type-home-find，下面一条线，打着字时线变深）：空着写「描述要找的项目」，后面轮流写几种说法；右边是认出来的时间（黄底胶囊，点一下去掉）、「清除」、个数（等宽字，数字数过去；照条件筛过时数字下面垫一道黄，后面写「/ 380 个项目」）。往下滚，它缩成 home-find-stuck-h 高的一条停在工具栏下面。
  分类条：一排图标、名字、个数，图标用这个分类的颜色，按下的是白胶囊；个数跟着条件变，0 个的变淡；放不下时两头淡出、各一颗小箭头；有子分类的第二行列出来。鼠标停一小会儿，墙上别的类压暗。
  时间轴：一个月一根柱子（c-bar，高低开方着画，至少画两年），下面写年份；给了条件时，对得上的那一截是深色。选中的一段垫黄底，别的变淡；停在一根上，上面一条深灰小条写哪个月、几个。
  墙：剩 49 个以上是平时那档（home-s，封面、名字、最多两行话）；13～48 个大一档（home-m，多一行分类、语言、星数、日期）；2～12 个再大（home-l，多三行介绍）；只剩一个时封面在左、字在右，两颗按钮。
  每个月第一块上面写月份，换年的写全、深一点。对上的字标黄，墙上看不出来为什么对上的另写一行对上了哪里。分堆的（新收藏的、部分匹配、意思相近）上面一行标题。
  正在收进来的（第 12 张：贴的网址、手机发来的）在墙最上面占着位置，大小照 home-m 那一档：封面先画星图，名字下面一颗状态小点、一句走到哪了；没收成的写原因，下面「重试」「移除」。收好了原处换成真的封面。
  条件一变，留下的从原来的位置滑到新位置（t-layout），新来的淡入，走的原地淡出；减少动态效果时直接换。没有中文介绍的，时间轴和墙之间一条浅灰（几个、为什么、一颗按钮、能收起来），找东西时不出现。
  第一次收星标（第 19 张，照 HiGitHub 的引导）：大输入框下面一块（底 c-group，圆角 r-float，高 home-start-h），左边是字和按钮，右边一片星；几步都在这一块里换，不去设置：填用户名（填错了就地红字）→ 正在统计 → 选收哪些 → 收着（「12 / 128」、〔暂停〕）→ 收完，点「完成」收走。星和没有封面的项目那张星图是一套画法：没收的是淡灰小点，收了几成亮几成，从右往左一座座连起来，不另画进度条。收着时下面接两行，「中文介绍」「封面」各说清现在怎样，缺模型的一颗「选择模型」，当场弹菜单选，选完还在原处，绿勾；一个能用的模型都没有时才去设置「模型」。和设置「GitHub 星标」是同一份数据；换了页、关掉再打开，从那一步接着。在找、贴着网址、在一个分类里时让开；平时新点的几个（不到 10 个）不出这一块。这一块在的时候，不再说「尚无项目」和缺模型。
- GitHub 项目的详情（GitHub这条线第 04 张，2026-12-23 用户看过小样定的）：和视频一样宽（detail-media-w）。从上到下：2:1 的封面（没有的画星图，和墙上是同一张）→ 名字（type-project-title，等宽字）→
  一行 13 灰字：作者（小头像、名字加粗，点了去他的页）· 星数 · 语言 · 许可证，窄了只在「·」处折 → 一句话（type-title-sm）→ 不再维护的一行灰字 →「打开 GitHub」（强调色）「官网」→ 话题（浅灰胶囊，只是写着）→ 说明书。没有的那一样不出现、不留空；不写哪天点的星。
  换封面（第 09 张）：平时封面上什么都不压；指着封面、键盘走到时，右下角（离边 12）淡出两颗深色胶囊（h-btn 高，c-scrim-hover 底，隔 8），「更换封面」在左、「重做封面」在右。点开「更换封面」，贴着它的小面板：两张一排的 2:1 小图（宽 project-thumb-w），正用着的一圈强调色，下面写「默认封面」「HiGitHub 封面」「自选 · 哪天」「重做 · 哪天」，最后一格虚线框是「选择图片」。
  点一张马上圈过去、封面跟着换，面板留着能接着比；换的时候新图盖着旧图淡进来（dur-swap），墙上那张一起，不露灰底。没换成的圈回原来那张，提示条写原因。换过的都留着，能来回换。
  重做封面（第 09 张）：按钮上写着大约多少钱「重做封面 · 约 0.24 元」（不用括号，全角括号右边会空一截），不知道价钱的不写。点一次画一张，原来的封面不动。在画的时候这颗按钮原地换成「正在重做封面 · 12 秒」，排着的写「等待重做封面」，不用指着也看得到；画好自己换上，跟换封面一样淡进来，「更换封面」里多一张。没画成的，按钮那一行收走，封面底下一条深一档的（c-player-bar，r-float）写原因（最多两行，指着看全），右边「重试 · 约 0.24 元」和关闭；没等到、接口那边可能已经画好的，这颗是「继续获取」，不写钱。关掉项目、去别的页，侧栏底部那一行也写着（「正在重做封面」「正在重做 2 个封面」「1 个封面未能重做」），点开列出是哪几个、为什么。没有模型时按钮照样在，点了提示条指到设置「模型」或「AI 功能」。
  几个一起重做（第 18 张）：右键菜单的「重做封面」「重做 N 个封面」、多选工具栏的画笔。先弹确认框（choice）：要点两行「生成图片 · 费用」，有接着取的、正在画的各多一行，下面写最多同时几张、原来的封面会保留。侧栏底部写「正在重做 N 个封面」，点开只列在画的那几个，排着的收成一项「取消等待中的 N 个」。
  有中文介绍的（第 06 张起，几块的叫法和先后照小样，和 HiGitHub 的预览一样）：一句话写介绍里的，紧跟着「是什么」一段（type-body，离一句话 8）；按钮下面 24 是四块，两两并排、块和块横隔 32 竖隔 24，一块窄过 project-intro-min 就排成一列：能做什么 | 什么时候用得上，怎么用上 | 别人会怎么叫它。小标题 13 半粗次要色；一条条前面一个 4 的小圆点，条和条之间多 4；怎么用上是三行「形式、部署、密钥」，名字次要色；标签（浅灰胶囊，用途的在前、技术的在后）跟在别的叫法下面，没有别的叫法的那一块写「标签」。有标签就不再写话题；翻译只换说明书，不换介绍。
  自己改介绍（第 13 张）：按钮那一行的「编辑介绍」（没有底色的那种按钮）点了，一句话到标签那几块原处换成表单，按钮那一行收起：小标题和平时一样，能做什么、什么时候用得上两栏并排、每行一条；标签是带 × 的胶囊，「添加」开勾选的小面板。自己改过的那几样，小标题那一行靠右写「重新生成时保留」和一颗强调色的「不再保留」。存好以后，介绍最下面一句小灰字写着改过哪几样。
  归档（第 14 张）：只有 GitHub 有。菜单里「归档」和「移到废纸篓」隔一条线放在一组，在它上面，不用红字；侧栏最下面、「废纸篓」上面多一行「归档」（带条数，也能把项目拖上去）。那一页是封面墙，不是首页的大输入框，最上面一行淡淡的说明；卡片右下角原来写日期的地方，取消了星标的写「已取消星标」。里面的菜单和按钮是「恢复」「彻底删除」，不说「从废纸篓放回」。
  重新生成的先看再换：同一处摆一块浅灰底（c-fill，r-float，四周 20）：标题和「使用新介绍」「保留现有介绍」一行，下面只列不一样的几样，左边现有（次要色）、右边新的，窄了上下排。
  标签、话题都能点，回首页找它。工具栏左边「关闭」那颗后面一颗胶囊写着「6 / 369」，两头是上一个、下一个（只有从首页点开的有）。
  没有介绍、正在写、没写成时（第 08 张）：一句话下面 12 一行 13 次要字加一颗小按钮——「选择模型后，可生成中文介绍〔选择模型〕」「尚无中文介绍〔生成〕」「正在生成中文介绍，完成后显示在此处」（没有按钮，前面蓝点）「未能生成中文介绍：原因〔重试〕」；原因长了折行、按钮换到下一行，没有按钮的那一句也留按钮那么高，点了下面不跳。写好了自己换上。「更多」里「生成中文介绍」随时能点，已有的重写，写好才换掉旧的，重写时那一句写「正在重新生成中文介绍，完成后自动替换」。
  相近的项目（第 10 张）：话题（有介绍的是那几块）下面 24、说明书上面，最多四个，最像的在前。小标题和介绍那几块一样；一个占一行：左边小封面（宽 project-thumb-w、2:1，r-row），隔 12 是名字和一句话（最多两行），和几个来源混着排的列表里那一行一样大；上下隔 16，够宽时（字那边不比封面窄）两个并排、横隔 32。整行能点，指着垫 c-hover，四边各宽出 8，字和封面还在原来的线上。点了详情原地换成它（往原处淡入），铺满着也不退出；不写有多像，也不写为什么像。够不上的、没打开语义搜索的，这一块不出现。
  说明书上面一条标题条（SectionBar，和评论区同一个零件：小标题、约几分钟读完、右边「翻译」），往下滚时停在工具栏下面，两条都是实的纸、线在下面一条的下沿；正文照 MD 排，开头的大标题和项目名一样就不再写。放大铺满时左边有目录，第一条是项目名；跳到一节时停在标题条下面 16。
- 「提示词」那一页（提示词第 02 张，2026-12-28 用户看过小样定的）：自己一种版式，不套图片那面墙，也不套 GitHub 的首页；一整块都是它，没有右边的详情。字和尺寸在令牌区「提示词页」那几组里。
  工具栏的标题就是「图片 视频 前端 文字」，点了换着看四类：和别的页的标题一样大（type-title-sm），一直写着；正看着的是主文字色，另外几个是图标灰（c-icon）；后面 12 号写各有几条，搜着、筛着时是搜到几条，没存过的不写。页面里不再另写大字，墙从工具栏下面 list-top 起。
  滚下去以后，隔一条竖细线写滚到哪一组。窗口窄了先不写这个，再不写条数，再把模型收成一颗图标，最后搜索框收成一颗放大镜，点进去才伸开；四个字总在。换一类，新的一面从那一边 prompt-lift 远淡进来，从最上面看起；去看一眼原来的收藏再回来，还在原处，展开着的还开着。
  墙（图片）：一排四到八张，有并排的、有上下叠着的，拼得四边都齐，缝处处 prompt-gap，图不变形；上下两条缝只差几像素的，挪到一条线上，为这个一张图每边最多裁掉 3% 多一点。太长太扁的（1:3～3.5:1 以外）在墙上裁一点，点开是全的。效果图四周的白边在墙上裁掉。
  七天里新来的在最前面「最近」（文字没有），满七天落到自己的分类里；再往下一个分类一组，标题贴着图的左边。图片、文字不到 20 条，视频、前端不到 40 条的不分组；凑不成一排的照平常的高靠左放，差一点就满的撑满（最多比平常高四分之一）。
  平时墙上没有字。指着一张停一小会儿，画面往上抬 prompt-foot，露出背后纸上的名字和复制；指到名字那一行再往上抬，刚好露出提示词，字多的抬到三分之二、底下淡出，只差一行的抬到露全。点名字那一行就复制，字上扫过一道淡蓝，写「已复制」。
  没有配图的是一张写着字的纸（c-prompt-back），字一直露着：写得下就用大一号（type-prompt-words、type-prompt-paper-1～4，一共五号），最小的也写不下的往下淡掉；搜着时都用最小的。一排里最大的一格留给有画面的。「--ar 16:9」这样的参数不从中间折行。
  滚着、展开着时从鼠标底下经过的不抬。搜着的时候每一张都抬着，露出对得上的那两行，从一小句的开头写起，标黄。
  点一张：在它那一排下面分开一块（底是 c-prompt-back，和画面背后的纸一种颜色），图从它那一格长大过去，下面的让开，墙上别的退到 prompt-dim。左边大图，几张的下面一行小图，换一张照它自己的比例、左上角钉住、右边的字不动；从拼图上切下来的一格，小图里它后面跟着整张拼图，墙上左右划翻不到整张，看着整张时比例还写那一格的；右边是题目、出处一行、按钮、全文，窄了排成图在上、字在下。没有配图的只有字：十二行以内排一栏，再多就分成两三栏，最高占满眼前这一屏，还放不下的才排一栏、在里面滚；墙上那张纸的字淡下去，一开始收就淡回来。
  ← → 换一条：旧的合上，新的开在自己那一排下面。Esc、点大图、点墙上它空出来的那一格都是收起，回到点开以前的地方；连着点两下只算一下。那张在那儿露不到一半的，挪到整张露出来。
  留给人换的几处垫 c-accent-soft：点上去就地打字，同名的一起变，Tab 到下一处，「清除填写」全变回去；复制的是换好的。
  按钮那一排一行放不下，一样样收紧：填过的不出「填写」，按钮写短、收窄（「复制提示词」写成「复制」），收掉「原文 | 中文」（菜单里有），最后挨近些。填上字多出一颗「清除填写」，也还是一行，全文不往下跳。
  格子（视频、前端，提示词第 14、15 张）：一条一格，都一样大，画面 16:9 占满，左右隔 sp-16、上下隔 prompt-film-row；一格差不多 prompt-cell-w 宽，开着侧栏的平常窗口一排四格，窗口宽了是多一格，不是格子变很大。长的短的、段多段少、有没有视频，格子都不变。
  竖的、方的摆不满：有一格格画面的并排摆三个、两个时刻；只有一张封面的居中，背后垫它自己放大虚化的一张。连封面都没有的，格子里大一号写它做什么（type-prompt-card），没有这句的写前五段在演什么，再没有的写原文开头。
  画面下面一条细线（prompt-film-rule，c-prompt-rule）照时间段断开，长短就是秒数，没分段的是一整条；再下面名字、一行淡字，连细线一共 prompt-film-foot。淡字平时：视频写模型、几秒，前端写它做什么；「没有视频」「视频未下载」「没有画面」也写在这儿。几段视频、参考图几张只在点开以后写。
  指着一格停一小会儿就从头放，不出声，循环；细线变粗一点，放到哪黑到哪，淡字换成黑的，写几分几秒、这几秒在演什么。指着细线的哪一处就跳到那一秒。并排几个时刻的只在其中一格里放，别的退到 prompt-dim。没有视频、没下载的，左右划着一段段看在演什么；一段都没写的不动。移开、右键、滚走就停，淡掉再收。同一时刻只有一格在放。
  点名字、点淡字都是复制。搜着的时候淡字换成写着那个词的一处，标黄。
  点画面，在它那一排下面展开，从正放到的那一秒接着放；又点那一格是收起。左边大画面，底下一条矮的胶片就是进度条（点、拖，或者 Tab 到它再按 ← →），没放到的几段淡到 prompt-track-dim；再下面一行 prompt-play：放停、几分几秒、这几秒在演什么、换第几段视频、声音。右边题目、按钮、全文：正放着的那一段字是黑的，别的退成灰，自己滚到看得见；点一段开头的时间，画面跳过去。
  没有视频的，左边是封面，写着「没有视频」，底下把每一段几分几秒、在演什么列成一行行，宽的分两栏，放不下的在里面滚；点一行，右边原文滚到那一段、变黑。
  默认不出声，开过一次，后面的也开着。空格放停。减少动态效果时、离开这一页再回来时，不自己放。墙上那一格留在原处淡到 prompt-film-out，指着亮回来。视频放不了的写「视频无法播放」，留着那一格画面，字照样能看能复制。
  一套（提示词第 16 张）：先画几张图、再喂给后面一条去用的，墙上只露最后做成的那条，淡字里写「共 4 步」（连成品一起数），画面左下角排着前几步的小图，最多四张，一放起来就让开。前几步不在图片那面墙上，搜到了、只看标星时才单独露；成品移走了，它们回到原处。
  点开以后最上面一排步骤（prompt-step 高）照先后排：小图、第几步、题目，右头直接复制；一打开停在成品，正看着的那步垫白。点哪一步，下面换成那一步的画面和字，这一排不动。标星、复制、移到废纸篓动的都是眼前这一步。成品不写「需要几张参考图」：就是前几步做的。
  文字（提示词第 18 张）：原文直接铺在页上，不用指、不用点就读得到。一排三条（窗口很宽四条，窄了两条、一条），左右顶到边，列缝 prompt-note-gap、行缝 prompt-note-row。一格顶上一条细线，题目一行，下面是原文头六行（type-prompt-note）：空行收掉，没露完的最后两行淡掉、题目那一行右头写一共多少字。
  文字没有「最近」：一存就在它的分类里，正在来的在最上面单开一组「正在整理」。一组里当天刚存的排最前，其余从高到低，长短差不多的挨着；搜着、筛着、不分组时照原来的先后。先后和高矮一直照先露出来的那一份（平时是中文）算，换看另一份时这一条不换位置。
  指着一条，细线和原文变黑，右上出「复制」（宽 prompt-note-copy，盖在字数那儿），点它只复制、不展开。搜着时，搜到的不在头六行里的，从那一句露起；只写在「它做什么」那句里的，把那句摆在原文前面。
  点一条，在它那一排下面展开一整块浅灰（r-block，比几列字两边各宽 sp-20），它自己留在原处看得见，别的退到 prompt-note-dim。左边一栏（prompt-read-side）题目、它做什么、出处和多少字、按钮，右边全文（type-prompt-read，最宽 prompt-read-w），右上「收起」；题目和全文头一行的底线齐。标星和「更多」跟在按钮后面，一行排不下时按钮先写短，再不行两颗一起折下去。
  全文有多长就撑多高，不在小框里滚，往下读时左边一栏和「收起」停在工具栏下面。一字不动，不加粗、不挑重点，代码用等宽字、缩进照旧。多少字：汉字一个算一个，别的文字、数字一串算一个，标点不算。搜着点开的，自己滚到头一处。← → 和 J K 换一条，↑ ↓ 照旧滚页面。窄得摆不下两栏的，题目和按钮在上、全文在下。
  合集（提示词第 07 张）：一条收藏里同一类有十条以上的，只占一格（文字的不收：一格就是原文，收起来反而看不见）；侧栏、工具栏上的条数照旧数提示词。图片的是一小张印样：四列三排小格子，缝 sp-2，右下两格写名字和几条，格子窄了就让最下面一整排写字，矮到写不下两行的，名字和条数写成一行。名字是收藏的题目，超过 30 个汉字宽的只留头一小句。视频、前端的和别的格子一样大：三列三排小画面，放不下的末一格写「+几」，底下照旧名字和一行淡字。小格子里有画面的在前，同一张画面只放一回，没有画面的写题目。
  点它，在它那一排下面摊开：灰底（c-prompt-back）顶到这一栏两边，头上一行写名字、几条、出处，右边「更多」和收起，往下看时停在工具栏下面。小格子里的画面各自飞到自己的位置，下面的让开；里面的和外面一样用。再点它、点 ✕、按 Esc 收起，停回它那一格。能同时摊开几个，同一排里后摊开的在上面。
  搜着、筛着时不收着，搜到哪条露哪条，名字后面淡淡写着合集的名字；点开以后点那个名字，放开搜的，去看摊开着的合集。废纸篓里也一条条摆着，合集的名字只写着，点不了。
  外文（提示词第 08 张）：不是中文写的，按钮那一排多一颗「原文 | 中文」，有中文的先看中文，墙上露的也是中文；中文写的没有这一颗。还没有中文的，点了当场翻，这一颗自己就是进度：白的先退出去，再从左边长到几成，写「正在翻译 35%」，翻好了落在「中文」上，从头到尾一样宽，旁边的按钮不动。翻好的存着，下回直接有。
  换过去时一道柔边从上往下扫过全文：扫过的是新的，前头还是旧的，中间留一窄条空，两份字不叠在一起。正读到的那一行留在原处，墙不重排，视频接着放。减少动态效果时只淡进来。
  看着哪份，标黄的、能填的、复制的就是哪份；填过的字两份通用。搜的词另一份里写着的更多，先给那一份，自己换回来的照他换的。右键里也有一项：「翻译为中文」「显示中文」「显示原文」。废纸篓里的，有中文的照样能换，没有的不翻。
  改一条（提示词第 06 张）：右键和「更多」是同一份菜单。重命名、新建分类用起名的小面板：在墙上点右键的贴着那一格，展开着的贴着「更多」，不压住题目。菜单、小面板开着时在这一页上点一下，只收起它，不顺带点开或复制底下那条。「移到」里，这一类的分类打着勾；另外两类右边写会进哪个分类。正展开着的要离开眼前（删掉、换到另一类），先收回它那一格再拿走，撤销了再展开它；换到同一类的另一组，展开着的跟着走。
  自己放进一个分类的，七天里也不排在「最近」，当场就去那一组。分类没有图标，名字和上一层的字对齐；正看着的那一类行尾「＋」新建，分类上右键重命名、删除（里面的归到「其他」）。自己建的分类空着也列，标题后面写「暂无提示词」。
  换图（提示词第 13 张）：菜单里「移到」下面一项，照墙上露着的写「更换图片」「更换视频」，空着的写「添加图片」。小面板里是原文里的图：拼图切开的每一格、整张（角上写「整张」）、单独的几张，视频提示词连视频（写「视频」），没下载的不列，最底下写有几张。一排排左右顶齐，缝 sp-6：图少的高一些，不用滚就看得全；几十上百张的最矮 prompt-swap-least，在里面滚，一打开停在正用着的那一排。正用着的一圈强调色，指着的在框里放大一点。
  小面板贴着点右键的那一格，下、上、右、左挑盖住它最少的一边，里面变大变小还放得下就不换边。要等的写「正在读取原文中的图片」，先占满最后那么大，图来了整片淡进来。点一张圈马上过去，换好了面板自己收，不出提示条；没换成的圈退回去，提示条写原因。墙上旧的垫着、新的淡进来；展开着的画面从原来那么大长成新的，字跟着挪；原来没有图、刚补上的，字在新的地方淡进来。
  废纸篓是侧栏最下面一行，点开还是这一页：同样四类、同样的墙，不分组，后删的在前；墙上面一行淡淡的说明，后面跟着「清空」。工具栏只留搜索；一条的按钮是「复制提示词」「放回」「彻底删除」，能改的地方是普通的字。侧栏列着的分组照旧列着，点的那一行不挪。
  正在整理的几条在最前面占着位置，写走到哪一步，图还没下好的是一张空纸，好了原处换成图。没选模型、停住、没成的，在墙上面一条浅灰里说一句、带一颗按钮，能收起来，同一件事不再提；都好好的，没给「自动归类」选模型的也说一句（新收藏中的提示词不会自动识别），按钮当场选；后台连不上那一句也写在这儿。这条来了走了墙滑过去，已经滚下去的，眼前的不动。
  一条都没有时：一句标题、一句怎样才会有（不会自动识别的，写在收藏的右键菜单中怎么点），下面是淡淡的空画框，往下淡掉；用不上的按钮（标星、模型、搜索）不出现。
- 小红书、Instagram、抖音的图文详情两种排法：详情宽不下「图一栏 600 + 间距 28 + 字一栏 400」时图在上、字在下——图铺满正文那一栏的宽，高照眼下这张图自己的比例（张张画满、不留灰底；翻页时框跟着变高变矮，过渡用 dur-layout；比窗口还高的竖图往下滚看全，待定第 182 张）；宽得下时（一般是铺满窗口）左右排：左边图，右边作者、标题、正文、评论——图那一栏宽不变、高照眼下这张图的比例（不限到一屏、不收窄，张张画满），右边一栏和图一样高、最高到白块底下留 28，自己上下滑；图比这还高时整页往下滚看图，右边一栏停在原来的位置不走，每条都在同一个位置；翻页点用平台自己的颜色（小红书红、Instagram 蓝），圆点是白的、压在图的下沿。评论像小红书：头像、灰色名字、正文，下面时间和点赞，作者自己回的名字后面标「作者」。
- 哔哩哔哩动态、专栏的评论（哔哩哔哩这条线第 09 张）和上面一样，再多几样：UP 主自己回的标「UP 主」，置顶的标「置顶」（淡强调色底的小标，和「UP 主」一样高）；评论里的图是 note-cmt-pic 见方的一格格，点开看大图；存下的回复缩在被回的那条下面，头像小一号（avatar-xs）；没存下来的写一行灰字「另有 N 条回复未保存」；标题「共 N 条评论」右边灰字写「已保存 N 条」。
- 视频详情的播放区和小红书的图一样铺满正文那一栏的宽，高按视频的比例一起放大：横屏 16:9，抖音竖屏 9:16，自己拖进来的按视频自己的比例；铺满窗口时也不改成左右排。竖屏铺满宽会比窗口还高，所以最高到「看得见的高度减 vd-title-room」，宽按比例跟着收、居中：一打开就看得到整个画面和标题、作者。往下滚时播放区停在原来的位置不走，好边看文字稿边点着跳：滚多少缩多少，最矮缩到看得见的高度的一半；宽高按比例一起缩、居中，两边露出纸，不垫深色；缩的时候标题紧跟着它的下沿往上走，缩到最小以后文字稿从它底下滚过去，也不从工具栏那一边露出来。横屏视频一般本来就不到一半高，只停住、不缩。
- YouTube 的视频详情（YouTube这条线第 05 张）：简介下面多两行，和 Reddit 帖子一样——「翻译」（外文的标题、简介一回翻，字幕不翻），再下面数字那一行（发布那天 · 几次观看 · 几赞，收藏那一刻 YouTube 上写的）。数字那一行推文、Reddit、YouTube 是同一个零件：数加粗正文色、字灰，「·」两边一样宽，挤不下只在「·」处折行，离上面 sp-16。
- YouTube 没有字幕的视频（YouTube这条线第 08 张）：文字稿那里照别的平台出「转写」胶囊。转写要的视频下载工具不打进安装包，头一回点「转写」弹选择框（蓝的，不是红的）：「先下载视频下载工具？」，要点一行「大小 约 80 MB」，一句说只下一次、以后自己更新，按钮「取消」「下载并转写」；下的时候胶囊照「在做」画，写「正在下载视频下载工具 42%」，下完接着转。设置「视频转写」一组最后一行「视频下载工具」（原来叫「YouTube 工具」，哔哩哔哩的视频也用它，2026-12-24 改名）：写下好没有、两样的版本、什么时候看过新版，按钮「下载」「检查更新」。
- 哔哩哔哩的视频详情（哔哩哔哩这条线第 06 张）：下好的用 himind 自己的播放器放；没下的是封面，点了在播放区里嵌哔哩哔哩官方的播放器马上放（第 07 张，见下一条），右键能下载。在下时封面左下的胶囊写「正在下载 34%」。没下成时信息行下面 16 一块浅灰（vd-callout 那种样子），半粗一行「视频未能下载」、次要色一行原因，右边一颗小按钮「重试」，和两行字居中对齐；原视频没有了只写「原视频已不可访问」和「已保存的封面和简介不受影响。」，没有按钮，封面上的播放钮和左下的胶囊也收掉。要用下载工具、又还没下过时，和 YouTube 一样先弹一句问。文字稿（第 08 张）：平台给了字幕的直接是正文，末尾写「哔哩哔哩自动字幕」；没带来的，「转写」下面 8 一行小字写为什么、怎么补上，转起来就收掉；真没有字幕的不写。
- 哔哩哔哩点封面在线放、多集的选集（哔哩哔哩这条线第 07 张，2026-12-24 用户照小样定）：点封面以后正中的圆还在原处，三角换成转着的一圈（player-spinner），载入好了框淡出来；信息行下面 16 一块浅灰（和「视频未能下载」同一种），半粗「正在以 360P 在线播放」、次要色一行「下载到本机后可播放更清晰的画面。」，右边小按钮「下载」；在下时写「正在下载 34%」，下好了写「视频已下载」、按钮换成「播放本机视频」，不打断正在看的。选集在信息行下面 20、简介上面 16：小标题「共 24 集」（type-body-strong），后面次要色「已下载 3 集 · 总长 5 小时 27 分」，多过六集的最右边「展开全部」「收起」。一集一行 episode-h 高，左右各伸出 sp-12，编号和小标题左边对齐，正在看的垫 c-fill、标题半粗；右边是多长，再右边一格 16：没下的向下的箭头、在下的一圈进度（多长那里换成几成）、没下成的重试（多长那里换成红字「下载失败」）。没下到本机的标题是次要色。正在放的那一集编号换成三根跳动的短条（强调色），减少动态效果时停着。收着只露五行，正在看的在第二行，换一集整列滑过去。简介下面 16 一行数字：发布那天 · 播放 · 点赞 · 投币 · 收藏，和 YouTube 的一个零件。
- 哔哩哔哩的专栏（哔哩哔哩这条线第 07 张，2026-12-24 用户照小样定）像公众号正文那样往下读：开头和网页的正文一样（作者 · 专栏 · 收藏于哪天 · 约几分钟读完，下面大标题），图留在原来的段落中间，占满这一栏、窄的照自己那么宽不拉大，圆角 r-float，上面离字 sp-16、下面 sp-20，没加载出来就先占好大小；点开看大图，一篇的图一起翻。评论在正文下面。宽和哔哩哔哩的别的详情一样（720）。动态照旧图上字下。
- 哔哩哔哩转发的动态（哔哩哔哩这条线第 11 张，2026-12-24 用户定「转发的话和原动态一起存」）：作者那一行、转发时写的那句，下面 16 一张细边圆角（r-block）的卡片框着原动态，和推文详情里引用的那条一个样子；再往下照旧是收藏于哪天、评论。卡片里：小头像（avatar-xs）、名字、日期一行，点了在浏览器打开原动态；标题（type-body-strong）、字；图横着翻，圆角 r-float，离字 sp-12；原动态是专栏的照原来的先后排。原动态是视频、番剧、直播的，放浅灰一块：左边封面占五分之二、右下角压着时长，右边标题最多三行，整块点了在浏览器打开。原动态已经删了的，卡片里只有一行次要色「原动态已不可访问」。哔哩哔哩的图翻页点用它自己的蓝（c-bili-blue），和小红书的红一个道理。
- 详情和作者页的工具栏：一打开不写作者（下面就有）；作者那一行看不见了（滚上去，或者钻到停住的视频底下）作者的头像和名字才淡入，滚回来再藏起来。自己拖进来的视频、文件没有作者，工具栏不写标题。
- 作者页的横幅像一张圆角卡片，离白块顶和两边各 8；没有横幅、或者还没加载出来时，露出「头像放大再模糊」，颜色和头像一致；连头像图都没有的，用单字头像的同一种底色。不出现一大块空白。
- 列表工具栏的标题只有一行：这个列表有几条，跟在标题后面装进数字胶囊（「全部推文 〔5242〕」），不写千位逗号、不写「条」，切到未读、星标时是那一类有几条，0 条不显示；标题下面不写第二行（「不会自动清空，可以随时放回」放在废纸篓列表最上面一行淡淡的说明）。
- **「要不要找一找」卡片**（快速决策和技能第 15 张；2026-12-15 用户在三种小样里挑了光晕卡片）：新建分类、改了分类说明以后，问要不要在尚未归类里找能放进去的。
  两处都有、是同一件事（一处点了「查找」「不用」，另一处跟着变）：尚未归类列表最上面一块，写全部等着的分类；那个分类自己那一页也有一块，只问它——
  分类空着时在空状态那段话下面、窄一些居中（drop-card-w），有内容时在列表最上面。卡片是白底上左上一团淡蓝、右下一团淡紫（c-find-glow-blue、
  c-find-glow-lilac），一圈淡蓝细边（sh-find），圆角 r-float；在文章那种列表最上面时左右各离这一栏的边 row-inset，离第一条 12。
  在推文列表最上面时和一条推文同一副骨架（界面整理第 02 张）：通栏直角、没有框和影子，两团光直接打在纸上，圆在头像那一列、上下留白 20，几条挨着时中间一条细线。
  左边一个和头像一样大的圆（avatar-md），蓝到紫的渐变里一颗白色小星（c-find-badge），找完是绿底白对勾，停下是灰底灰暂停；圆在头像那一列，
  右边的字和推文的字左边对齐，按钮在卡片竖着的正中、右边和推文右边的时间对齐。右边从上往下：一句粗一点的问话（type-ui-strong，一行时对着圆心，
  分类名「提示词 › 写作」整个不折开）；尚未归类那块下面列出要找的分类胶囊（最多 3 个，再多写「等 N 个分类」）；在找、停下时一条进度条，
  右边写查到第几条（「35 / 128」，数字等宽）；接口暂时不通、正等着自己接着问时，进度条下面一个小钟和一句（type-caption、c-text-2）：
  「请求太频繁，稍后自动继续」，要等十分钟以上的写几点（「所选模型的额度暂时用完了，16:30 自动继续」），服务出错、连不上各说各的（第 18 张，
  2026-12-15 用户要的：到了限制解除自动续上，这时要有提示）；没问通时写为什么（最多两行，悬停看全文），是包装过的一句，不带接口的英文原话。
  不写要查多少条、发给谁（2026-12-15 用户定全部去掉）。
  要做的那一步是蓝底（查找、全部放入、继续），不要的灰底（不用、关闭）；在找时右边只有「停止」。「查看」弹菜单列出找到的那几条（点一条在尚未归类里打开它），
  最后一项是全部放入。好几个分类等着点时并成一块。没给「自动归类」选模型时，等着点的那一块不出现；一条都没找到的不出现。
- 作者页的条数写在资料卡里：数字粗、大一号，后面只跟两个字（「**176** 收藏　**3** 星标　最近收藏于 2 天前」）；第一项跟着筛选变。
- 列表里的一条推文（2026-12-22 用户看过小样定，界面整理第 02 张）：头像一栏、右边一栏，右边每样东西左右都对齐，从上往下只有四样——
  谁和什么时候（一行 type-ui 灰字：左边名字，右边标过星的金星、分类、时间），最要紧的那句（type-body-strong，最多两行），接着的话（type-body-tight、c-text-soft，有图两行、没图三行），图；上下留白 20，图离字 12。
  那句是从原文里挑的第一句，不改字、不用 AI；网址不混在话里，单独一行写短的，几个就写「等 3 个链接」。全文、互动数、@账号（鼠标停在名字上也看得到）、是不是译文都在详情里，列表里不写，也不能展开。
  字号只有两种（13、15），深浅三档；中英文之间自动留缝，句首的标点不缩进。鼠标指到这一条，右上角的分类、时间换成标星、放进分类、「更多」，最右那颗的笔画和图的右边对齐。
- 推文配图（同一天用户定：「所有图片不管是一张还是两张还是三张都要做到占满全部宽度，图片只能在文字下方」）：图都在字下面、占满正文那一栏，左右不留空，每张各自圆角（r-float）、各画一圈细边。
  一张：照原图比例铺满，比方形还高的裁到方，留上面那段（crop-y）。几张：一样高排成一排，正好占满；排下来太矮、看不清的（横图几张、五张以上）左右滑：第一张和字对齐，右边露出下一张的一截，滑出去一直到这一条的两边。
  滑的箭头平时不在，鼠标放上去才出：开头只有向右的一颗，中间左右两颗，到底只有向左的一颗（h-slide-go）；触控板横着划也行。一条最多给 20 张。引用卡片里的图照同一套。详情里不裁：每张都铺满宽度、按原比例整张显示；每张各自圆角（r-block）、各画一圈细边，上下两张隔 sp-8，一眼看出是几张（待定第 28 张）。
- 推文详情的日期和查看、转帖、喜欢、回复写成一行（「2026年10月18日 · 41万 查看 · 860 转帖 · …」）；几点几分放在日期的悬停说明里。推文串照 X，作者接着发的几条一条一条往下排，头像之间一条 1 像素的竖线连起来，两头离头像一样远。纵向间距分两级：主推文里面各块之间 16，主推文到推文串 32，到「评论区」那一条 12（标题那一条自己有 48 高，字上面还空着一截）——段内紧、段间松。
- 「我记的」都在详情最底下一条（界面整理第 03 张，2026-12-22 用户看小样定）：左边「分类」「为什么收」，各跟着几颗标签和一颗「＋」；右边几颗图标：知识库、复制路径给 AI、在访达中显示，查证过的前面多一片银杏叶。高 h-foot，上沿一条细线接到列表和详情中间的竖线，两头和正文对齐；一直钉在这一栏最底下，内容不从它底下过，每个来源都是这一条。
- 一条收藏拆出了什么（知识库第 23 张）：拆过的那本书按下，悬停写「已拆出 9 句说法、2 条其他内容」；点它开一块小面板，贴着按钮往上长、不盖住它，宽 grown-w，窗口矮时跟着矮（没拆过的直接开「存到知识库」小窗，按 L 总是开小窗）。里面三段，灰小标题写着几句：「已归入知识树」照主题分，一个主题一枝——名字前一片绿叶，茎从它的柄上下来，一句一片叶子长在茎上，形状和颜色就是那一句的标记，收在最后一片的柄上；「未归入知识树」每句下面灰字写为什么（AI 说的、「已手动移除」「待归类」「等待归入知识树」），只有待归类的点得动；「其他内容」是图标、名字、哪个方向。先一共列十四句，几个主题平分，写「还有 12 句」、那一枝的茎往下淡掉，点了列全；一个主题分不到两句的，全收着只写名字和几句，点了展开；另外两段先列四条，只多出一条的不收着。标题、叶子、图标左边一条线，几行字左边一条线，一句写满一行再折。最底下一排按钮不跟着滚：「在原文中查看」「存到知识库」，右边灰字「移出说法」（没有别的内容时写「移出知识库」），能撤销。打开时茎先长出来、叶子一片接一片，开了减弱动态效果直接摆好。
- 拆成一句句说法的那个方向，用户看到的名字是「长到知识树」：左栏不单列它，它的句子从树上那一句的依据里、从那条收藏的小面板里看。用户自己建的「查阅」方向照旧有自己的列表和条目页。
  - 永远一行：标签放不下在自己那一格里左右滑，滑得动的那一头淡出；「＋」和右边几颗一直看得见。两格一起让的时候谁也不会被挤没，原因只有一颗时不让。× 平时藏着，指到那颗标签时盖在名字右头，标签不变宽。
  - 查证过的写总评（知识库第 13 张）：这一条 600 宽起，几颗图标左边写一片银杏叶加总评，不垫底；挤的时候它先让，让到 96 宽才轮到标签。不到 600 只留那片叶子，指着才写「查证：…」。点了看它的原文哪句能信。没查证过、一句都没查成的没有这一格。
  - 小面板从它上面往上弹；有这一条时右下角的提示条抬到它上面，不盖住按钮。
  - 文件路径不写出来（一长串没人读），悬停和点了以后的提示条说清复制的是什么。
- 详情里的字怎么排（同上）：先看见说了什么，名字、时间、数字、翻译都退成 13 灰。主推文里最要紧的那句（列表里露的同一句）半粗，点进来接得上；长过 60 个字宽的不加粗，推文串、评论也不加粗。空一行就是另起一段，段和段隔 12，不管原文空了几行；编号、点、横杠、表情开头的行，换行以后和字对齐、不缩回行首；字一个不改。
- 翻译一段段显示（2026-12-26）：翻好一段换一段，没轮到的先是原文；刚换上中文的段淡入一下（t-control），正在读的那一段停在原处，不被上面变短的带走。「翻译」那一行写「正在翻译 35%」，后面一条细进度条（progress-w 宽，照字数算；槽里一道光慢慢走，停在 0% 时也看得出在动，减弱动态效果时不走）；只有一两段的不写数字、不画条。那一行滚出去了，工具栏右边多一颗白胶囊：进度圈加百分之几，点了滑回那一行。停在半路的写「已翻译 60%」和「继续翻译」，翻好的留着。评论区照旧写条数。文字稿的「翻译」一样，卡片那一行放不下时进度条先收短。
- 存进来的后台自己翻（待定第 274 张，2026-12-30）：打开就是中文，下面照旧是「译」和「显示原文」。还排着的，外文下面写「等待翻译」和「立即翻译」；轮到它时写「正在翻译 35%」，和自己点的一样，评论区那颗按钮这时写「正在翻译」、前面呼吸的点，点了不算。没翻成的写「自动翻译失败：」加原因和「重试翻译」，和正文一样宽，长了折行，按钮不折；GitHub 说明书的标题条放不下整句，只写「自动翻译失败」，原因放进悬停说明。正文好了、评论没翻成的，原因放在「重试全部翻译」的悬停说明里。
- 评论照列表的样子（同上）：名字、账号、时间一行 13 灰，下面 15 的字；「翻译」和喜欢数同一行；开头的「@谁」是灰的，真的网址才是链接色。一段对话和一段对话之间一条细线，左右和正文、图对齐，同一段里回来回去的几条之间不画。标题那一行右边的「全部翻译」「仅保留作者本人」只是几个字，不垫底；停在工具栏下面时才有细线，和工具栏那一条是同一条。
- 属性表（「图片文字」「视频文字」两行，图片在上）：上下各一条细线，一行 40，不垫灰底；没有能认的图、也没有视频时整块不画。
  所有来源都是这一张（2026-12-10 用户定）：推文在推文串下面，小红书、Instagram 在「收藏于哪天」那一行下面、评论上面，视频在简介下面、文字稿上面，
  文件在正文最后；公众号在原版下面，和原版的正文那一栏左右对齐。

## 十一、交互

- 单击打开；⌘ 点选、⇧ 连选、空白处拖框多选；选中两条以上时工具栏变成批量操作，详情里显示叠起来的卡片。详情里选几条评论删时也是同一套：⌘ 点一条条选、⇧ 点从上次点的那条连到这条，规矩和列表一样（待定第 41 张）。
- 键盘：↑↓/J K 移动，空格开关详情，S 标星，T 分类（可打字筛选或新建），L 存到知识库，U 未读，O 在浏览器打开原帖（自己拖进来的视频、文件是「在访达中显示」），⌘[ 返回，⌘] 前进，⌘C 复制路径给 AI，⌘⌫ 废纸篓，⌘Z 撤销，⌘A 全选，Esc 退出多选，⌘F 在此页中搜索，⇧⌘F 搜全部，⌘K 到处找，⌥⌘S 侧栏，⌘1–9 按侧栏从上到下切，? 查看快捷键（打开设置的「快捷键」）。这些键写在一份键表里（`web/src/shortcuts`），按键照它认，悬停说明、菜单、⌘K、菜单栏里写的键照它写；除了 ↑↓、Esc、⌘1–9、⌥⌘, 和视频、图片、鼠标那几样，用户都能在设置「快捷键」里改（待定第 40 张）。⌘Z、⌘A、⌘C 在输入框里永远归输入框，不管改给了谁。
- 每条内容的常用按钮是同一组五个：标星、放进分类、存到知识库、复制路径给 AI、在浏览器打开原帖（推文叫原帖，其他来源叫原文）；一行一条的列表（推文、文章、文件）和图墙的卡片上只有标星、放进分类和「更多」，另外三个在「更多」里；详情里标星、打开原帖在顶上，放进分类、存到知识库、复制路径在最底下那一条。平时没有按钮，标了星的在时间前面、图的右上角有一颗小金星（c-star），鼠标指到就换成按钮，不会同时有两颗（待定第 38 张）。详情工具栏按管什么分成两颗胶囊：左边管这个面板（关闭、铺满窗口阅读），右边是对这一条的操作（标星、打开原帖、更多）。
- 导出：每条的「更多」（详情工具栏、右键、多选）里有「导出 ▸ 导出全部媒体 / 另存为 MD / 另存为 HTML」，先选导出到哪个文件夹，每条导成里面的一个文件夹（重名加「 2」，不覆盖），收藏本身不改；导完右下角说一句、带「打开文件夹」，有拿不到的说几个；在导的时候侧栏底部写「正在导出 3/10 条」，点开能取消。另存的 HTML 只有浅色一套，颜色、字体、字号、间距、圆角、正文宽都照令牌区抄（后台的检查核对，令牌改了它跟着改）。公众号文章存下来的原版网页（原版.html）是例外：它就是微信电脑版的文章页本身（剥掉外层，样式用微信自己的，见 docs/adr/0015），不用令牌；窗口里看原版时，外面那一圈照令牌。
- 拖放：直接拖（正文上先按住一小会儿，按够了那一行的灰色圆角块轻轻缩一下、带着阴影浮起来，四周的白边不浮，待定第 30 张）；拖起来缩成小卡片，多选是一叠带数量；落点是分类、知识库、新建分类、废纸篓，落点上垫选中的灰块；侧栏收着时自己弹出来。收藏拖到分类上是「加上」（一条可以在几个分类里）；知识库的条目只能落到知识库的分类上，是「挪过去」（一个条目只在一个分类里）。
- 拖文件进窗口：视频、PDF、MD 拖到窗口任何地方都行，整个窗口蒙一层浅色、正中写着「松开即可添加到 himind · 视频将添加到「视频」，PDF 和 MD 将添加到「文件」」；松手后跳到那个来源、打开第一个；别的类型说一声收不了。
- 分类排序：侧栏的分类按住那一行直接拖就能换位置，不要把手；按下没挪动就松手还是点开它。拖起来的那一行浮起来跟着手上下走，别的行平滑让开，Esc 取消。有子分类的连子分类一整块浮起来一起走；子分类只在自己那几个里换，拖远了停在那一组的头尾；拖着时鼠标路过的行不变亮。
- 子分类（快速决策和技能第 04、09、16 张；先是全部摊开，2026-12-14 用户改成能收起）：最多再分一层。子分类在上一层下面，往里缩一格（图标列加图标和字的间距），行高、字号、图标和上一层一样，不画连接线。打开 himind 时都收着；点一下上一层的名字看它的内容、同时展开，再点一下收起，能同时展开几个。有子分类的名字后面跟一个淡淡的小箭头，收着朝右、展开朝下，只是告诉人下面还有，点的是整行。正看着子分类时（跳过去的、退回来的、刚建好的）它上一层自己展开。拖着内容在收着的上一层上停一小会儿，它自己展开；挪到别的分类上，它照旧开着、新的那个也展开（上面的不收，光标下那一行就不会跑，也不在顶上垫空；待定第 147 张用户定）；放完一起收回去，用户自己点开的不动。展开收起 0.24 秒、下面的行平滑让开。点上一层看到下面全部的、数也一起算（两处都在的只算一条），点子分类只看它自己的。「⋯」里：最上层的有「新建子分类」；自己没有子分类的有「移到 ▸」别的分类，子分类还能移到「最上层」。删有子分类的多一级：「仅删除此分类」（子分类移到最上层）、「连同子分类一起删除」，都能撤销。侧栏、列表、工具栏标题只写子分类自己的名字；离开了侧栏那棵树、看不出是谁下面的地方（详情、搜索条件、⌘K、放进分类的小面板打字筛的时候）写「生图提示词 › 人像」。
- 触控板两指横划：和浏览器一样，往右划返回、往左划前进，窗口哪里都能划；窗口边上冒出圆形箭头跟着手指走，划够了变实心、马上跳，这一划剩下的惯性全吞掉；指针在小红书、Instagram 的图片上时，左右划只管翻图（一张图也一样），绝不返回或前进；想返回就把指针移出图片再划，或者点「‹」、按 ⌘[。小红书、Instagram 的多图轻扫一次只换一张，到头就停、不绕回。行上不做划动操作（标星、删除没有二次确认，划错了就误删）。
- 看大图（像「快速查看」）：点详情里的图片（鼠标是放大镜），图从原来的位置放大到窗口正中，背后铺一层深色（c-viewer）、把后面糊掉，红绿灯照样在；比窗口小的图照原大小，不放大。几张图时右上写「2 / 5」，左右两颗圆按钮、← →、两指轻扫翻，一次一张，到头停住（图往那边顶一下），不绕回；看大图里两指横划只管翻图，绝不返回或前进。Esc、空格、点图外面的深色关掉，图缩回原来那张。右上「存储原尺寸图片」选 WebP（体积小，原样拷一份）或 PNG（兼容性好），存进「下载」，尺寸是原图，重名的加「 2」；存好了提示条写存成了什么名字，带「在访达中显示」。长文的封面和插图、推文里的动图也能看大图：动图循环播、没声音，存的按钮写「存储为 MP4」、不出格式菜单。只记了原地址的图（那个来源的媒体下载关着）照样能存：先从原网站下原尺寸那张，提示条先写「正在下载原图」，原网站拿不到了写「原图已不可访问」、那张换成替换图、按钮灰掉。开着时别的键不往下交（不会在看不见的列表上标星、删除）；菜单栏里点了什么先关掉看大图再做。
- 图片原地放大（图片页第 01 张）：图片墙不分栏，点一张，图从墙上那一格长大占满墙那一块，墙淡掉、那一格空着，侧栏照旧；Esc、空格、↩、再点一下缩回那一格，翻远了墙先滚到那一张再缩。长大、缩回到一半又点，从眼前的位置接着动，不跳。多大：左右各让 28，上面让开工具栏、底下让开那一条，整张放进来；原图小的最多放到两倍，图标大小的照原大小、垫一块底；长截图照看得清字的宽往下滚，特别扁的照看得清的高往右划。工具栏左边关闭、铺满窗口，中间「3 / 60」，右边标星、用默认程序打开、更多；最底下一条左边写名字、宽 × 高、哪天收的（放不下先去掉日期，再去掉宽高），右边还是分类、为什么收、存到知识库、复制路径。← →、两指横划、鼠标到两侧浮出来的圆钮换上一张下一张，换的时候横着滑一小截，按住一路过去直接换，到头顶一下；↑ ↓ 滚动这一张。换到别处再退回来，还是这一张开着，不再从墙上飞一回。开着「减少动态效果」只淡入淡出。
- **视频播放器**（待定第 26 张）：himind 自己的，推文详情、列表、视频详情都用这一个，不用系统的播放条。没放时是封面，正中一颗播放按钮（深色半透明的圆），左下角写时长；鼠标移上去右下角浮出「⋯」（h-row-btn 大的圆，还没放也能直接下载）。放起来换成底下浮着的一条深色玻璃控制栏（c-player-bar 加 player-blur，胶囊，离画面边 8）：播放、放到哪、进度、总时长、喇叭（指着时正上面竖着浮出音量条，和喇叭一样宽、拖着跟手，控制栏里别的不动）、「⋯」、全屏；放着的时候鼠标一动就出来，停两秒收起，移出画面马上收；按键盘也出来，两秒后收。正在用就不收：鼠标停在控制栏或音量条上、拖着进度或音量、「⋯」的菜单开着、用 Tab 走在里面；用完重新数两秒，用鼠标收的尾、鼠标已经在画面外的马上收。停着（暂停、放完）一直在。收的时候玻璃、按钮、音量条、在下的那一句一起淡出，往下沉 8（出来 dur-fast，收起 dur-control，慢一点），收了那块不接鼠标。鼠标箭头只在全屏里跟着藏，一动就回来；窗口里不藏，随时要移去点别处（2026-11-30 用户定）。两头的时间一样宽，放着多出一位时进度条不动。画面窄过 player-narrow 的（列表里两个并排）收掉时间和喇叭，「⋯」里多一项「静音」。点画面停、放，双击全屏；详情里空格停放、←→ 退进 5 秒、↑↓ 音量、M 静音、F 全屏（列表里不接键盘，↑↓、空格照旧归列表）。画面的比例和那一格不一样时两边（上下）露黑，不裁。同一时间只放一个，列表和详情里的都算在内；不做滚到就自动放。
- 播放器的「⋯」：深色玻璃的菜单（和控制栏同一种），浮在控制栏上面、右边对齐，不盖住它。最上面一行行直接挑：播放速度（0.5 倍、正常、2 倍，2026-11-30 用户定只要这几样）、推文的视频还有清晰度（五档以上的放进下一级）；隔一条线是下载视频 ▸、在 X 上查看，下一级的底边不低过这一级。清晰度是这一回换着看哪一档，接着放，不动存着的那份：存好的那档放本机的，别的在线放，放不出来退回原来那份、提示条说「无法在线播放 1080p」。全屏时菜单画在全屏的画面里，照样能用。
- 推文里的视频（媒体下载第 03 张）：存好了放本机那份，没下的放原网站给的那档，原网站拿不来了换成白底灰字「原视频已不可访问」（点了去 X 上看）。下载视频 ▸ 下面每档一行，名字写几 p（照常见的 270、360、480、720、1080、1440、2160 写，X 给的 1080×606 写 720p，归到最近的一档，写出来一样的只列一档；待定第 23 张）、同一行右边写约多大（估不出写明），存好的那档打勾；挑一档就下，提示条说「正在下载 1080p，完成后将替换原有版本」，下的时候写「正在下载 1080p」（没放时在时长那里，放起来在控制栏上面、跟着控制栏收起），下载失败写哪档下载失败、为什么。正放着的时候下好了不打断，停下来再换成本机那份。右键里也有「下载视频」（见「菜单」）。
- 详情里只在备份里的图片、视频（备份整理第 10 张，2026-12-15 用户看过小样）：那一格是替换图（原网站没了的照旧写「原图已不可访问」「原视频已不可访问」，本机文件打不开的写「本机文件已丢失」，Instagram 没下载、原地址过了期的写「未下载，原地址已失效」），字下面隔 sp-12 一行小号按钮「从备份恢复」，视频旁边并排一颗「在 X 上查看」，字和这一行一起在格子正中；看大图里的替换图一样；图上右键「查看大图」下面多一项「从备份恢复」。点了这一条只在备份里的几处一起写「正在恢复」（按钮在做），取回来当场换成图，列表那一格也换；备份硬盘没连上，那一行换成小钟加次要字色「连接「Samsung T7」后自动恢复」，连上以后自己接着；没成写红色小图标加「未能恢复：备份中没有此文件」，按钮改「重试」。
- 两台 Mac 往同一份备份里写（备份整理第 02 张，2026-12-15 用户看过小样）：设置「备份」的「备份状态」里，整理备份那几行下面多一行，标题「「MacBook Pro」还在用吗？」，小字标黄写「它也在备份到「Samsung T7」，清理已暂停」（几个位置连着写），右边两颗小号按钮「已不用」「还在用」；「已不用」先弹确认框（选择那一种），「还在用」直接办，办完这一行没了、提示条说恢复清理了。点「已不用」先读那台的备份（第 11 张，2026-12-16 用户看过小样）：按钮转着、小字换成「正在读取「MacBook Pro」的备份」；那台多存了的，确认框要点写「仅在「MacBook Pro」中的收藏　5 条」，下面列前三条（标题、来源），补充两句「连同图片和视频并入这台 Mac，保留分类、星标和已读状态。」「以后「Samsung T7」只按这台的收藏清理。」，确认写「并入这台 Mac」，确认后提示条写「正在将 5 条收藏并入这台 Mac」、进度在整理备份那一行；没有多存的确认框照旧；读不到时标题「无法读取「MacBook Pro」的备份」，写原因和「连接后再点「已不用」。」，确认写「仍然标为不再使用」、焦点停在「取消」上。还原窗口里「查找备份」找到几台 Mac 的备份时，状态行写「已找到 2 台 Mac 的备份」，密码下面多一行「Mac」：一块和输入框同一种灰底、同宽的列表，一台一行、行高同输入框（h-field），左边电脑名、右边小字写最近一份什么时候和多少文件多大，选中的那行最右一个勾，行间一道细线；「Mac」两个字和第一行上下对齐（它上面让出灰底里的那点空），默认最近备份的那台；只有一台的不出这一行。
- 列表里的视频（待定第 26 张）：点正中的播放按钮就在那一格里放，点封面别处照旧打开详情；放起来以后点画面是停、放，不打开详情。滚出去就停。「⋯」里只有播放速度、清晰度。以前存的、没有能放的地址的，点了打开原帖。
- 推文里视频的文字（视频转文字第 01 张；待定第 29 张改成一行胶囊加一张卡片）：推文详情属性表最后一行「视频文字」（有视频的才有；第一条、推文串、评论里的视频，引用的那条不算），视频下面不画任何字。一个视频一颗胶囊，和「复制路径」一样是小号次要按钮，状态都写在胶囊里：还没转「转写」；排着灰点「正在排队」；在转呼吸的点「正在转写 34%」（一段还没转完不写 0%）；在校对呼吸的点「正在校对」；转好了「文字稿」加向下的小箭头（展开时朝上）；没转成红点「转写失败 · 重试」；接口断着、过一会儿自己再来的是灰点「稍后自动转写」「稍后自动校对」「稍后自动翻译」（待定第 300 张）。为什么排着、为什么没转成，鼠标停在胶囊上看。几个视频时胶囊前面写「视频 1 · 」「视频 2 · 」（后台照 内容.md 的先后数），转好的写「视频 2」。服务没设好时还没转过的不出胶囊，这一行写差什么（「请先在设置中选择识别方式」）、带「打开设置」（到设置「AI 功能」）。点转好的胶囊，这一行下面展开一张卡片（浅灰底、圆角 r-float、内边距 12 / 16），同时只开一张，点另一颗换成那个视频的；卡片顶上左边「校对稿｜时间线」分段切换（默认校对稿；没校对过的只有时间线、不出切换；原来叫「原文」，改叫「时间线」免得和翻译的「显示原文」撞名），右边「收起」；展开就是整份，一页超过 8 段时卡片底下也有一个「收起」，收起后焦点回到那颗胶囊。时间线左边一列时间（等宽、次要字色，悬停变强调色加下划线），点了页面滚回那个视频、从那一秒开始放；没识别出说话的写「未识别出说话内容」。卡片底下一行说明字号的次要字色小字写谁转的、谁校对的（「转写：whisper-1 · 校对：DeepSeek-V3」，本机模型写「Qwen3-ASR 1.7B（本机）」），放在左边，那颗「收起」照旧在右边；以前转好的没记，不写。外文的（后台照第 24 张的规矩判：汉字占多数、没有假名的算中文）卡片右上角在「收起」前多一颗「翻译」：用设置「AI 功能」里「翻译」那个模型，时间线、校对稿两页都翻，等回话时按钮在做；翻好了换成「译」小标加「显示原文」，两页都画译文，点了换回原文、按钮写「显示译文」，收起再开还是译文；没选模型提示条带「打开设置」，别的原因提示条写「翻译失败：…」、按钮写「重试翻译」。重新校对以后校对稿的译文作废，又出「翻译」，只补翻校对稿。卡片底下的小字跟着写「翻译：某某」。
- 图片文字（图片文字第 01 张）：有图的收藏，详情属性表第一行「图片文字」，每个来源都有（图片页没有这一行，只有右键）。一条收藏一颗胶囊，和「视频文字」的一样大：没认过「识别 3 张图片」（一张图写「识别」），在认呼吸的点「正在识别 2/3」，认好「2 张，152 字」加向下的小箭头，只数有字的；一个字都没有时不出胶囊，写「图片中没有文字」；没认成的右边小字写几张、为什么，认过一部分的再跟一颗「识别其余 2 张」。点开在这一行下面展开一张浅灰圆角卡片，一张图一行：左边小图（点了滚回正文里那张，多图一次露一张的由它自己翻过去；原版在框里滚不过去的放大看），右边「图 1」和它上面的字，先露六行、再长「展开全文」；右上角「全部复制」「重新识别」「收起」，单独一张的复制指着才露。
- 图上右键「复制图内文字」，在「查看大图」下面：认过的直接拷；没认过的先认这一张，认好自己拷走，右下角说「已复制图内文字」，带「查看」（展开那一行、滚到这一张）；没字的那张写「图内没有文字」、点不动。动图没有这一项。
- 视频来源的视频文字是正文（抖音这条线第 07 张；小红书的视频笔记照抖音）：视频详情的简介和处理那一行下面，小标题「文字稿」（type-body-strong，和原型一样），没转好时小标题下面一颗胶囊，说法、点了做什么都和推文「视频文字」那一行一样（服务没设好时写差什么、带「打开设置」）；转好了小标题下面直接是整份——没有卡片的灰底、没有「收起」，「校对稿｜时间线」切换跟在小标题右边（离小标题 12），「校对」「翻译」在这一行最右边，小标题这一行和下面的字隔 8；时间线、校对稿、底下谁转的小字和卡片里一样。点时间线里的时间，上面停着的播放区从那一秒放。
- 文章里附带的视频（公众号这条线第 25 张，2026-12-17 用户定「和推文一样放信息表那一行」）：文章为主、视频附带，视频文字不当正文——原版下面一行「视频文字」，和推文那一行同一份（几段视频各一颗胶囊、标「视频 2」，点转好的在这一行下面展开卡片）；原版的样子不动。点卡片里的时间，在原版里那一段视频上盖播放器、滚到眼前、从那一秒放，已经在放的跳过去；之后在原版里直接点视频照旧从头放。
- 图文里夹着的视频（Instagram这条线第 07 张）：和文章里附带的一样，一行「视频文字」，在「收藏于哪天」下面、评论上面，离上面 16；「视频 2」照夹着的视频先后数。点卡片里的时间，图那一块翻到那一张、滚到眼前、从那一秒放。网站说没有声音的视频不出胶囊：那一颗的位置写一句「视频 2 没有声音」（只有一段时「视频中没有声音」），左右各让开 6；单独一段视频的，「文字稿」小标题下面只写「视频中没有声音」。
- 开始时机、几条一起转（视频转文字第 04 张）：设置「视频转写」里「开始时机」两样——「手动」（默认）、「下载后自动开始」（第一条、推文串里的视频下载到资料库就排上；评论里的不自动转，网上的服务按次收费；转过的不再转；服务没设好不排，说明里写「语音识别服务设置完成后，才会自动转写」）。列表多选、右键、详情工具栏的「更多」里，选着的有带视频的推文时多一项「转写」（排在「导出」后面）：这几条里的视频一起排上（第一条、推文串、评论里的都算），右下角提示条说排上几个、跳过几个转过的；服务没设好时提示条带「打开设置」。转到哪了在详情「视频文字」那一行的胶囊上各自写着。「开始时机」的说明写短（「在详情或列表的「更多」菜单中点「转写」」），下拉框留在右边不被挤下去。
- 文字稿跟着放到哪亮（2026-12-17 用户定，小样「浅蓝底」「跟着滚，你一动就停」）：视频放起来以后，时间线里正在说的那一句垫一块很浅的强调色底（c-now），左边的时间变蓝（c-accent），字不挪——底比字左右各宽出 sp-8、上下各 sp-2，圆角 r-now，句和句之间的距离照旧；一打开还没放过时一句都不亮，停下以后照停的那一秒亮。整理稿没有时间，不亮。视频停在顶上的详情（视频详情、小红书视频笔记，含嵌着放的 YouTube）里，正跟着看（上一句在眼前）时那一句快走出看得见的地方（离底边不到 48），文字稿自己滚一截，把它放到看得见那一截靠上三分之一；在顶上看视频、文字稿还在下面时放起来不滚（不把页面拽下去、不把视频缩小）。正跟着看（那一句在眼前）时自己滚了（触控板、滚轮、拖滚动条、PageUp/PageDown/Home/End；点播放器、暂停不算）就不跟了，往下滚到还不在眼前的文字稿不算；那一句不在眼前时文字稿正中、离这一栏底边 16 浮一颗白胶囊「回到正在说的」（箭头朝那一句在的方向），点了滚回去接着跟；点时间线里的时间也接着跟。推文的视频不停在顶上，只亮不跟着滚（跟着字滚会把视频滚走）；公众号的视频在原版的框里放，框还不报放到哪，先不亮（待定第 177 张）。
- 校对视频文字（视频转文字第 05 张；待定第 29 张挪进卡片）：设置「视频转写」里「自动校对」一个开关（默认关），用设置「AI 功能」功能分配里「校对」那个模型（和「翻译」并列）；开着时说明写用的哪个（「使用 某某，可在「功能分配」中更换；已有的文字稿可点「校对」单独处理」），没分模型时写请在「功能分配」中选择。卡片里校对稿那一页一段一段（正文字号，段间 8）；排着校对是灰点「正在排队校对」、在校对是呼吸的点「正在校对」（胶囊上也写「正在校对」，点开能先看时间线），校对失败是红点「校对失败」、原因鼠标停上去看、带「重试」，时间线照样能看；开着校对、以前转好没校对过的，卡片右上角多一颗「校对」。关着校对时卡片只有时间线（第 01 张的样子）。
- 自动翻译文字稿（待定第 29 张）：设置「视频转写」里「自动校对」下面一个开关「自动翻译」（默认关，网上的模型按次收费），用功能分配里「翻译」那个模型；开着时外文的校对好（关着校对的转好）接着翻，两页都翻，中文的不翻。说明照校对那一行写：关着「将外文文字稿译为中文；关闭时可在文字稿中点「翻译」」，开着「使用 某某，可在「功能分配」中更换」，没分模型「请在「功能分配」中为「翻译」选择模型，否则不会翻译」。排着翻、在翻时胶囊写「正在翻译」，翻好几段后带百分之几（灰点、蓝点，点开照样看原文），卡片右上角「翻译」在做；没翻成卡片右上角写「重试翻译」，原因鼠标停上去看，点了直接翻（和手动点「翻译」一样）。
- 存到知识库和拆解进度两扇小窗（知识库重做第 04 张）：小窗里的方向和默认勾哪几个都要到了才亮出来，「为什么」那一行一开始就占着位置，打开后不自己长高；悬停一个方向出它的适用内容。进度窗口里做完的一件，一句说完拆出几条；补到哪个主题的一个主题一行（小叶子、主题名、灰字写补了什么），待归类几句也一行（左栏那个图标），整行能点、和勾方向的行一样高；别的几样灰字、点不了。
- 设置「知识库」的拆解方向（知识库重做第 04 张）：一行一个方向，左边图标（和名字隔 sp-12）、名字下面一句适用内容（放不下省略），右边「管理」和开关；按住一行直接拖排先后，和侧栏分类一个手感；行间细线从名字左边开始，最后一行「新建方向」也对齐名字。「管理」是宽一档的弹出窗口（sheet-w-wide）：左边一列名称，右边是框，写几行的框名称和框里第一行对齐；默认选中、沉淀是开关带一句说明；最下面一条细线之下是「试跑」（选一条最近的收藏、「试跑」），拆出来的每一条垫浅灰块，只看不存。
- 待归类和最近更新（知识库重做第 04 张）：待归类里几条收藏的线收到一片空叶子上，定了叶子长成绿的；分三组：「确认主干」（等着新主干的，写明这根主干的收录范围，等同一根的几项点一次一起办）、「可以新建主题」（三条收藏起）、「收藏还不够」；像一个主题的写「相近主题」，能直接归进去；只像一根主干、一个分支的写「建议位置」和它在哪（「阳台种花 › 浇水」），点了走到那儿，没有归进去那颗按钮，「新建主题」时它排最前；前两组的主要按钮一直露着，次要的指到这一项、焦点进来才露出来；树上还一根主干都没有时不出「新建主题」「移动到」（点开是空的）；办过的留在原处能撤销。最近更新右边一栏一回一回，点中的展开写着补到哪几个主题（给同一个主题做的几件收在它的名字下面，一件一行，名字只写一回）；左边知识树只亮这一条收藏自己的几根线（从它收进来那天那一组点里出来，到每个动到的主题各一根；树小、一根茎就是一个主题时，这个主题的几片叶子一起亮），别的线、叶子和没动到的主干退得很淡，茎上只写亮着的名字（这一屏几回的名字先都留好位置，换着点时树不挪；窗口窄了先缩没亮的叶子，再收起没亮的主干名，还摆不下才换成一根主干一根茎），土里那一组写准确的那一天；从那一条引一根线沿栏边落进那组土里。点中一回时线先落进土里，再长到叶子、叶子亮起来（t-grow），开了减弱动态效果直接摆好。树和右栏之间不画竖线；能撤回，新建出来的主题能挪到别的分支。
- 知识库里的线（知识库重做第 03、04 张）：一根线就是一条收藏，几条就几根，整棵树、主干页、分支页都一样。树小的时候一根茎一个主题、一片叶子一个方面，收藏比方面少时线都给最顶上那几片，顺着茎上去，底下几片挨着茎长，不为它们多画；收藏全彻底删了的主题只补一根从树干起的。查阅那种条目页每一句往主题牵的线，从这一句和它下面的原话后面才弯，路上隔着别的句子也从它们的原话后面过，不从字上划过去。
- 知识库里从一句走到另一头（知识库重做第 04 张）：从搜到的一句、条目页、收藏底下小面板里的一句走进主题，先点中页上从它来的那一句（几句都是，取最靠上的），已经在眼前的不滚，看不到的滚到离顶三成处，右边依据和线一起亮好；只管走进去这一回，返回再来照离开时的样子。从依据的一句原话走到收藏，标黄的只有它自己那一处：跨过加粗、链接、换行都连成一块，几行的原话挨着标，找不到一半的当没找到、不标。
- 知识库主题页的正文（知识库第 12 张，2026-12-28 用户照小样定）：一面一节，节题就是那一面的名字，靠左排、不两端对齐（夹着英文和数字的行会被拉得一松一紧），一个数和它的单位不拆到两行。题目下面那一排是整页的说法，一句一片叶子，照标记一组一组长在细枝上，组下面写标记和几句，几组的叶子一样宽，放不下时一起收窄；点哪一片去到页上那一句。「要点」提到最前、不写节题，「有争议」排在正文最后。几样东西各有各的排法：几格（大字一句、下面一行小字，格和格之间一根细虚线；几格一样宽，大字不折行，比一格还宽的那一格多占一点；四格一行放不下的两格一行，三格的不换成两格一行，免得空出一格；都放不下的一格一行，大字在左、小字在右，各对齐成一栏）；两栏清单（左边名字、右边一句）；表（名字、数、一段话，数对齐；要比大小的那一栏在每行底下画一根横条，首选的那一行横条亮一档）；只有名字、一个数、一句短话的表排成榜，横条跟在数后面、话跟在横条后面；表下面没写出处的一段是给表做的说明，小一号灰字，最后一句引出下面名单的，那一句照正文排；有争议的一件（题目右边写算哪种不同，「没有定论」用红字；下面几方并排，各自的大字下面画红色波浪线）；能照着用的一段（出处的叶子和「复制」浮在右上角，和头一行齐，头一行的字让开它们；开关、文件名不从中间断开）。几条收藏都说到的一句，句末叶子旁边写几条。正文里的日子照读法写「12 月 5 日」，一格里只有它的写「12月5日」，不是今年的带上年份；直接写在句子里的网址不带开头的 https:// 和末尾的斜杠。来源一行放不下时截断名字，日子总是整个的。中间那一栏不到 500 时：四格的要点两格一行，表里那一段话另起一行，榜上的话也另起一行；不到 400 时三方争议折成一方一行。
- 知识库主题页先写结论（知识库第 32 张，2026-12-30 用户照小样选「换成新的」）：正文里写了「结论」一节的页这样排，没写的照上一条。
  - 从上到下：题目和一句话、结论、常见误解、待补充、叶子那一排、详细内容（收着的各节）。整页对着同一条竖线：左边一栏宽 kb-when，写情况、流传的话、节名；右边写选什么、其实怎样、那一节的一句话。
  - 结论一条三样：情况（几种情况一种一行）、选择（大字，折行时叶子跟着最后一个字）、代价（下面小一号灰字）。情况后面一根细线引到选择跟前、末端一个点，走在选择头一行字的正中；点中的、指着的那一条，线和点变绿。整条都点得着。
  - 点中一条结论，依据栏写「综合 由 2 句得来」，列出那几句，每句下面小灰字写标记和谁说的；再点一句看它的依据，上面一颗「‹ 综合」退回来。一打开选中头一条。
  - 常见误解：流传的话底下画红波浪线，收藏里真有人这么说的长着叶子、点得着，看错在哪；右边那句照正文的句子点。这里讲过的有误的话，页上不再单拎一遍。
  - 详细内容一节一行：节名、一句话、小箭头，行间细线；点了原地展开，点的那一行停在原处；标题右边「全部展开」。去里面某一句时它那一节自己展开；离开再回来，展开的还展开着。这样的页左边不列目录。
  - 展开以后一行一件事：左边讲的是什么（挨着几行讲同一样的只写一次），右边一句话，后面小灰字写谁说的、哪天发的；挨着几行同一个人同一天的只在头一行写，原文没写日子的只写名字。这里只有一处来源的句子不画点线。表、命令的出处在下面单独一行。
  - 正文不到 460 宽：情况摆到选择上面，不画那根线；名字和一句话也上下摆。只剩一栏时，点中的那一条下面摆依据，没点以前不摆。
  - 按存入顺序看时各节全摊开，一条结论等撑着它的几句都来了才出现，一条误解等说错的那句来了才出现。
- 知识库主题页改一段（待定第 297 张）：原地变成一整块白底细边的框（sh-field），里面一行一格，字号、加黑照页上那几样，不露星号、竖线、减号。格子没有边，指着垫半层 c-fill，光标在的那格垫满；每格高度跟着字长。
  - 加黑的半句单独一格，后面的话在它底下；「名字：说明」和三栏以内的表左右分栏，短的一栏有多宽占多宽；四栏以上的两格两格折着排，每格前面写栏名（type-caption、c-text-2），窄于 460 一格一行；能照着用的一段、引用垫着原来那层底。
  - 每条右边留一格放删除（叉），指着那一条、键盘走到时才露；清单、步骤、表的末尾一颗「添加一条」「添加一步」「添加一行」，灰字，和上面的字左对齐。
- 知识库主题页左边的目录（知识库第 12 张）：来源往下，列页上有哪几节，滚的时候停在顶上，看到哪节哪节加深；点了滑过去。左边那束线一个来源一根，讲到哪节就在哪节分出去；查证翻过的网页平时不画线，点中哪一句才从那几处汇成一根牵过来。
- 知识库主题页的来源和依据（知识库第 11 张）：左边先列收藏，再列查证翻过的网页，分「原始出处」「第三方」两组，写那一处叫什么、不写网址，名字后面括号里的说明只写在依据里（那里一行放不下就折行写全）；以前查的没记是哪种，归「查证来源」。用到的句子多的排前面；一组多过 8 处的先列 5 处，剩下的收成一行「还有 N 处」（箭头站在图标那一格），点了就地展开，正文不动。点中的句子用到收着的，亮的是这一行，线也从它牵出去。点哪一处就开那一页，点中的那一句用到的几处一起亮。依据那一栏先写为什么这么标，再写几月几日查证、各处说了什么，最后是收藏里的原话；原话和查到的对不上，紧挨着写「有遗漏」「有误」「已过时」和差在哪。来源排到题目下面时（两栏、一栏），几组各自横着排，「还有 N 处」自己占一行。点一条收藏看它的原文，正看着原文的那条再点一下回主题页；原文删掉的也点得开。
- 知识库主题页的「相关资源」（知识库第 22 张）：正文和「相关收藏」的后面、「待补充」的前面，列着看完能直接拿去用的条目，一个拆解方向一组，照拿来做什么排先后：照着写的、能打开的、能挑来写的；一样都没有，整节不出。一组先列 3 个，更多的点「全部 5 个」就地展开。每个写名字和最多两行的摘要，整块点进它自己那一页；右边是当场能做的，有网址的是「打开」。模板跟在下面一块浅底里：先露五行，没露全的底下淡出、放一颗「展开全文」；「复制」浮在右上角，头一行的字让开它，拿走的总是整段；〔〕里要自己填的字用 c-kb-green-text。指着一行，整行连它的模板垫浅一层，名字那一行的右头出「移除」（键盘走到也出），移除了提示条里能撤回。
  - 拿掉的往回收，补上来的同时往外长，底下的只挪一回；撤回来的、「全部」多出来的一样长出来、收回去（t-control）。一组里都走了，小标题跟着走。长的读到底点「收起」，开头已经滚过去的，按钮留在鼠标底下，上面的落下来。减少动态效果时直接换。
- 知识库的选题写没写过（知识库第 25 张）：每条右边那一列短栏，「来自」上面多一行「状态」：未写、已写、已过时，后面一个小箭头，点它开小面板改，标过的靠右写哪天标的；写好的再多一行「发布」，写发在哪，点了去浏览器看。一打开只列未写的，工具栏右边「未写｜已写｜已过时」切着看，旁边的星只看标过星的；工具栏不到 440 宽，三种收进一颗按钮、点开是菜单。左栏那一行只数未写的。时效里写着日子、过了还没写的，题目浅一档、排在最后，状态后面写「可能已过时」，不替人改成已过时。它自己那一页，这几样跟在题目上面的「选题」后面。
  - 改状态的小面板：三种一样一行，点哪行就是哪一种；「已写」那一行右边是贴发布链接的框，不贴也行。一打开光标就在框里，贴上、↩ 就是已写，↑↓ 挑别的；贴了字点别处也存，Esc 不改；去别的软件拷贝链接，回来面板还开着。网址写错，框红一圈、字留着，提示条写原因；已经点到别处去的，提示条上「接着改」。标成另一种的那条在原处淡出，下面的滑上来（减少动态效果时直接换），提示条能撤销。
- 按存入顺序看一个主题（知识库第 14 张，2026-12-28 用户照小样定）：两条以上收藏、写成了正文的主题页，底下多一条：「播放」、「按存入顺序看」、一条收藏一颗数、「查证」、「整页」，底下的框收成它右边隔开的一颗圆（点了，那一条让开，框对着正文展开；收起来再换回来；在做事、刚答完时从那颗圆往右展开写出来，右边不到 240 的还是一颗圆）。停着的那一颗垫淡绿，「整页」垫灰；多于九条、或者窄得排不下，收成「‹ 6 / 14 ›」。
  - 走到哪一步，正文只留到那时说过的话，说到一半的收成一句整话；总结、相关资源、待补充、相关主题、更新记录最后一步才出来。右边那一栏写这一条带来了什么，分「新增」「重合」「有争议」，查证那一步分「改正」「补充」「有争议」「证实」，点一处滑到页上那一句、亮一下。只剩一栏时它排在正文前面。
  - 正文里新来的、改正的、补上的垫淡绿，对不上的垫淡红；早就有、又说到的只把叶子旁那个数垫成绿的小圆，证实的只在叶子底下垫一小块。左边那束线只亮这一条到它讲到的几节，目录里那几节后面跟一个小绿点。
  - 换一步时原来就有的挪到新的地方（t-walk，和那束线一起站定），新来的淡进来；正读着下面的，眼前那一段停在原来那么高。点页上的一句，回到整页、点中它。←→ 一步一步走、两头接起来；Esc 先停下，再回整页，再退一页；放着的时候在别处按下就停。开了减弱动态效果直接换好，放照样往下走。
- 看一条收藏的原文哪句能信（知识库第 13 张，2026-12-28 用户照小样定）：几栏、题目、左边的来源和主题页一样。题目写总评，没有总评的写这一条的标题；上面一行小字是从哪个主题来的，点了回去；下面那排叶子多「有遗漏」「有误」「已过时」三组，最右边写哪天查证的；没有日子的，有总评就空着，没有总评写「未查证」。同一条收藏拆出好几份的，题目写最要紧的那份，别的列在最下面。
  - 原文排在一张白纸上（左右各留 kb-sheet-pad）：纸头写平台、作者、哪天存的，最右边「打开原文」去那条收藏；图小小一排（最高 kb-shot-h），不裁也不放大；表里字多的一栏宽一点，几个字的格不折行，还放不下就横着滑。
  - 查过的话字底下画线：已证实绿实线，单一来源、观点灰点线，要当心的几种红波浪线；一句说完的地方长一片叶子，紧跟着末尾那个词和标点，不单独落到下一行。几句叠着的，线照最短的那句画，叶子各长各的。
  - 理由挨着自己那句，一句一条：头一行和线头齐；几句挨得近、理由挤在一起的摊开，整堆的中间对着那几句的中间；先写标记和写进了哪一面，再写为什么、查过哪几处，从那一句牵一根细线过来。左边那束线也换成这一条的：它自己的接到纸头，翻过的网页各接到撑着的那一句。点线、叶子、理由哪一样，几样和左边那几处一起亮；指着时先淡淡亮一下。
  - 超过 1600 字的，离查过的话两行以外的收起来，写「略去 446 字」，点了就在那儿展开；长表、长代码只收中间几行，上下还是一张。原文里找不到的那句排在纸的最后，写「原文中找不到此句」；原文已经删掉的说一声，照样列着存进来时的原话。
  - 只剩一栏时，每条理由紧跟在自己那一段下面，垫 c-group。
- 在知识库里找（知识库重做第 06 张）：在知识库哪一页按 ⌘F，底下的框里都先放好「知识库」这一颗，找的总是整个知识库。打字时框里先列对得上的主题、句子和条目，回车到同一页看全部。左边知识树只亮找到的那几片叶子、只写它们的名字，土里的线和日期都退下去（不知道是哪几条收藏）；右边一栏按主题一组一组，最多六组：名字、灰字写它在哪、最多三句对上的说法（句末跟着标记；一句都没对上的写它的一句话），最后是最多八个条目。名字左边一个点，从树上那片叶子引一根绿线到它：横着缓缓过去，路上绕开写着的名字；照树上一股线的道理，同一根枝上的几片叶子，线出来走一小段就并成一股挨着走（隔 2px），整股一起绕名字，快到右栏了再一根根散开各落到自己的名字前面，谁在上谁在下照右边名字的先后（叶子那头要换位的在并拢那一小段里换完，散开后一根不交叉）；一股一股长出去（t-grow），结果换上一批时留下的那几根、那几片叶子不再长一遍。鼠标停在右边一组上（或键盘停在它任一行上），它那根线和那片叶子照旧，别的几根和几片退淡，移开就回来。模型还没起来时先列按字找到的，第一行上面那截空当里灰字写「正在按含义查找」，最像的也说不准是不是，同一处写「没有完全符合的结果，以下内容比较接近」，它们来去、下面的几行都不动；只按字找的，最下面灰字「本次仅按文字匹配」。窗口窄了树让开，只剩右边一栏，框留在底下正中，字在框后面淡出去（最近更新也是）。到了这一页，↓ 从头一行起一行一行走，头一行再往上回到框里、带着这句话。
- 知识树还一个主题都没有时（知识库重做第 08 张）：不画空状态图标，画成这棵树的第一天，位置和长大以后一样。土里是用户的整个收藏，一条一个空心点、一根淡线，长成一棵小银杏，七片叶子只有虚线的边；拆过的那几条是实心绿点、绿线。左上角一句话说明，下面「如何开始」三步，每行一片小叶子，做完填绿、没做一圈细线，轮到的那一步字是主文字色，整行能点。底下树根让开的那一处是一个框，只写现在该做的一件事和一颗主要按钮（选模型、去存一条、待归类、看进度、重试），做完一件自己换成下一件；搜索的框收成它右边的一颗圆。框下面两行灰字写会把什么发给哪个模型，没选模型时也写。树苗躲着左上角的字，窗口矮了先把自己缩矮，整幅一屏看完；再矮才上下滚，框钉在窗口里。长出来时每根线错开一点往上长（t-grow），开了减弱动态效果直接摆好。
- 设置「模型」的决策模型（快速决策和技能第 10 张）：自己一组，排在接口模型下面，样子和它一样（一行一个，名字、服务商 · 用在哪，悬停出「测试」）。添加窗口第一格是「服务商」下拉：五家有名字的，一条线，再是「其他服务」三种格式；不预先选中，灰字写「选择服务商」，选了自动填地址和模型名。选给自动归类以前弹一个选择框「允许将新收藏发送给「某某」？」，要点块三行写发什么、不发什么；焦点停在「取消」上，免得在填写窗口里多按一下 ↩ 就算同意。
- 设置「模型」的图片生成模型（GitHub这条线第 09 张）：自己一组，排在决策模型下面。一行写「服务商 · 每张约多少元 · 用在哪」，没有「测试」：试一次要花一张的钱，收在添加窗口左下角的「试画一张」里，按钮上写着大约多少。窗口多一格「同时生成」（1 到 8 张，下拉）、一格「每张价格」，官方接口替用户填上，下面写是哪天的定价；自己改过就不再替换。试画的结果是封面的 2:1，和上面几个框左右对齐：正在生成、画好的图、没画成的原因都在这一格里，窗口不变高。它只给「AI 功能」里的「重做封面」用，第一个加进来的自动选上；那一行选了模型才有「编辑提示词」，窗口里能改、能恢复默认，两处会自动换掉的地方（项目名、项目介绍）得留着，少了不给存、说缺哪个。
- 设置「模型」的向量模型（待定第 303 张）：自己一组，排在图片生成模型和本地模型之间，样子和接口模型一样（一行一个，服务商 · 用在哪，能测试）。添加窗口没有「服务商」下拉，四格都自己填。它只给「AI 功能」里的「语义搜索」用：语义搜索还空着时，头一个加进来就接着问给不给用，确认框三行写发送全部收藏和知识库的文字（约多少字）、一同发送什么、不发送什么，下面写大概多少钱，焦点在「取消」；同意过的那一家不再问。改了地址或模型名，存好接着替他选上，没成才说「语义搜索需重新选择模型」。
- 「AI 功能」里的「语义搜索」（待定第 303 张）：下拉框里先是「不使用」「本地模型」，一条线，再是加过的向量模型；本地模型没下载时右边灰字「未下载」，点了只出提示条说去哪下，不改选择。选上后说还剩几条、完成前可能搜不全。用着向量模型时，下面「处理方式」一组不出（那几样只管电脑上算的）；「处理进度」照旧，停住了写红字原因和几点自动重试、按钮换成「重试」，只是等一会儿的不用红字。
- 设置「模型」最下面的本地模型（搜索第 04 张）：语义搜索、本地语音识别各一行。右边按状态是「下载 5.4 GB」（点了先弹「了解更多」那个窗口说清要下哪几样、从哪下、放哪，确认了才开始）、进度条加「暂停 / 继续 / 重试」、下好了是开关。说明那一行：在下写正在下哪一样，再写这一步自己下了多少、约多大、每秒多少、剩余多久（「12 MB / 约 100 MB · 60 KB/秒 · 剩余约 25 分钟」，刚开始量不出速度时只写下了多少，一点没涨照实写「0 KB/秒」；整条进度条照旧按总量走；待定第 25 张：运行环境只占总量的一点点，网慢时只写总的百分之几一直是「1%」，看着像卡死），后台没说这一步的进度时写总的百分之几；停着写停在哪；没下成写停在哪、为什么（后台的原话）；下好了开着时「有什么用」后面接「正在占用内存」或「未占用内存」。关掉开关时问删不删（红的确认框，焦点在「保留模型」，↩ 是保留；「删除并释放 5.4 GB」写着释放多少），删掉右下角说释放多少。停在半路的（暂停、没下成）说明后面也有「了解更多」，里面能删除未下载完的部分，删前问一句；在下的时候没有，先暂停。
- 返回：从内容里点进去的页面（点作者、#分类、搜索到的作者）工具栏最左边有「‹」圆按钮，⌘[ 也行；回到来处原来那一条，当时开着的详情也一起回来、直接摆回原样。侧栏是最上一层，从侧栏切过去不出「‹」。前进后退和浏览器一样：换一个页面记一步，同一个列表里换着看哪一条不算；搜一次算一步。从开着的一条点到相近的另一条（GitHub 的相近的项目）也算一步：列表、筛选都不动，列表里有它就选中、滚到露着，「‹」出在详情工具栏最左边，悬停写退回哪一条；这时在列表里换着看别的，「‹」就收起来。
- 收件箱（2026-12-03 用户定，样子 12-09 看定）：侧栏底部齿轮右边的图标，还有几条写在它右上角外侧一颗强调色的小胶囊里（没有就不画，最多写 99+，窗口不在前台时变灰）。点开是自己一页，比文章列表宽一点（inbox-w，一行里要放下链接和右边的按钮）：手机发来、要在 Chrome 里打开才存得了的链接（公众号文章，还有 himind 拿不全的推文），一条一行、新来的在上面，标题写「公众号文章」「@账号 的推文」（链接里没有账号的写「推文」），右边「在 Chrome 中打开」和「更多」（拷贝链接、移出收件箱，能撤销）；存好了那一行自己移走。GitHub 的项目、哔哩哔哩的视频和图文、Instagram 的帖子和短视频 himind 自己去收（GitHub这条线第 05 张、哔哩哔哩这条线第 10 张、Instagram这条线第 08 张）：标题写「GitHub 项目 · 名字」「哔哩哔哩视频」「Instagram 帖子」「Instagram 短视频」，小字最前面一颗状态小点加一句走到哪了（正在收取、等待收取、停着的写为什么和几点自动继续、没收成的写原因，原因的字深一档），没收成的右边是「重试」，「在 Chrome 中打开」收进「更多」；再试也没用的（要登录才看得到、不登录取不到配乐）没有「重试」，右边直接是「在 Chrome 中打开」；窄得放不下时先省后面的，再省原因的末尾。还不支持的网站不进来，哪儿都不提。收件箱里的推文要不要一打开就存，在设置「收集」总表下面那一行开关里，默认关。
- 设置是专门的一页（2026-11-18 用户定，和新原型不同：新原型里来源和设置的分页挤在同一个侧栏里，出去要自己去点来源）：点侧栏底部的齿轮或按 ⌘,，整个侧栏换成设置自己的——顶上一行「‹ 返回」，下面是「搜索设置」和分好组的各页；来源、废纸篓、底部的齿轮都不出现。「返回」、⌘[、Esc 都回到进设置之前那一页，原样摆回（看到哪条、开着的详情）；在设置里换着看哪一页不记步，一下就出得去。侧栏收着（窗口窄）时，「‹」挪到工具栏「显示侧栏」后面，随时有路出去。
- 设置照想干什么分（界面整理第 07 张，2026-12-22 用户定）：**收进来**（收集）、**沉淀**（AI 功能、模型、资料库、备份、统计）、**发出去**（给其他 AI 用）、**himind**（外观、快捷键、关于）。放新的一项照这个判：管内容怎么进来的放收集，管存下以后怎么处理的放沉淀，给别的 AI 用的放发出去；选用哪个模型在「AI 功能」，模型从哪来、接没接通在「模型」。改了页名，旧名字照样搜得到、跳得到（`tabs.ts` 的 was）。
- 设置「给其他 AI 用」（知识库第 07 张，2026-12-25 用户看过小样）：两组，上面「收藏、知识库和提示词」、下面「本地模型」。上面那组平时只有一个开关，说明里写关着会怎样；打开后多两行：「允许其他 AI 存入」（另一个开关，默认也关，关着写它只能查阅，开着写能存什么、新开对话后生效）；「接入说明」和一颗「复制」，地址、密钥都在说明里，页上不另列、不露出来，也不列谁接了。服务的端口被占时开关下面换成红字。
- 不给其他 AI 看（知识库第 07 张）：右键菜单、「更多」、多选里都有，排在这几条能做的事的最后、「移到废纸篓」那道线上面，图标是锁；选着的全标过了写「允许其他 AI 看」、换成眼睛。列表和详情上不加记号，点了用提示条说一声，⌘Z 撤回。废纸篓里的没有这一项。
- 设置「收集」（同上）：最上面「从哪里存进来」，Chrome 插件、iPhone、Telegram、GitHub 星标、网页圆钮各一行——左边状态标记、名字下面一句现在怎样；前四样右边「设置」（还没设）或「管理」，点进去是它自己那一页，最上面一颗「‹ 收集」回来，圆钮直接一个开关。要填一样东西的一行（用户名、密钥）：上面照常是名字和说明，下面一个框撑满、右边一颗和框一样高的按钮；没填对时说明换成红字写为什么，填的字留着。下面「来源」是一张总表：一个网站一行（图标、名字、存些什么），右边三列等宽（set-source-col）的勾「打开就存、下载图片、下载视频」，勾在列头正下方；做不到的那一格画一道短横，不写「暂不支持」；表上面一行是下载的总开关，关着时后两列变淡。Instagram 例外（Instagram这条线第 04 张）：原地址几天就失效，默认就勾着、不跟着总开关变淡，开关那一行点名写「Instagram 仍按下列选择下载」；它的小字不写存些什么，写为什么要下载、没勾的到时候会怎样；去掉勾先弹选择框说清后果，焦点在「取消」。同一个网站的事只在这一行里改，不再分到两页。
- 设置「GitHub」（GitHub这条线第 15 张）：两组。上面「待确认」只在有的时候出现，一行一个 AI 提的标签或分类：名字，下面「标签 · 来自 哪几个项目」（最多写三个，再多写一共几个），右边「忽略」「改用已有」「添加」；多于 5 条的先列 5 条，最后一行「显示全部 N 条」。下面「标签」是一片胶囊，用得多的在前，名字后面淡淡写几个项目用着，没人用的整颗淡一档；满 20 个才有搜索框。点一颗开菜单：编辑、合并、查看项目、删除。编辑和合并是窗口，合并后的名称先填用得最多的那个。改了的都在提示条上能撤销。有待确认的，GitHub 首页时间轴下面那一行说一声，「查看」到这里。
- 设置「GitHub」最下面的「重新整理」（GitHub这条线第 16 张）：两行「重新生成介绍和标签」「仅重新选择标签」，各写共几个项目、大概多少钱，右边「开始」；没选模型时写「未选择生成中文介绍的模型」，按钮换成「选择模型」。开始以后两行收起来，换成一行写整理到哪了，前面是进度圈，右边「暂停」。先整理 20 个样本，好了是「查看样本」：宽窗口，一个项目一段，左边现有、右边新的，只列不一样的几样（和「重新生成」先看再换那里是同一个零件），和原来一样的收成最后一句；底下左边写其余几个大概多少钱，右边「放弃」「替换并整理其余」。停着时是「结束」「继续」，出了毛病停住的用红字写原因。没整理成的列在下面，写名字和原因，单个「重试」或「全部重试」，先列 5 个。侧栏底部的任务条也有它一行
- 停用分类（GitHub这条线第 17 张）：只有 GitHub 的分类有。侧栏分类的菜单里「停用分类」挨着「删除分类」，不用红字；里面有项目的开下一级，最上面写「将 N 个项目移到」，列其他分类（不列它自己和它的子分类），分隔线下面是「尚未归类」。停用后提示条写移到哪，能撤销。停用着的列在设置「GitHub」的「已停用的分类」（在标签和重新整理之间），一行一个写哪天停用、含哪几个子分类，右边「启用」；一个都没有时整组不出现。
- 设置「GitHub 星标」最下面的「同步记录」（GitHub这条线第 17 张）：未能保存的在最上面，前面橙点、写哪天和原因、右边「重试」；下面一天一行「今天保存了 N 个」，小字写项目名，最多十二个；因取消星标归档的另起一行。两样各先列五行，其余收在「显示其余 N 条」里。只有最近 30 天的，一条都没有时整组不出现。
- 设置里藏着的「高级」页（待定第 37 张）：放只给少数人用的功能（现在是导入旧推文、从 HiGitHub 导入，以后测试用的开关这类也放这里），照 macOS 按住 ⌥ 才看得到的老规矩——平常按 ⌘, 或点「设置」没有它；按 ⌥⌘,、或按住 ⌥ 点菜单里换成的「高级设置」，侧栏最下面多出「高级」并直接打开它。打开过就一直露着（记在资料库的设置里），这一页最下面「隐藏高级设置」收回去、回到设置的第一页；⌘K 里没有它。导入旧推文正在导时，「资料库」页里照样写进度；从 HiGitHub 导入没导完、说明书没下完时，「GitHub 星标」那一页里照样写。动手前要说清好几个数的导入（几个新的、几个已有、分类怎么对），选了文件先弹窗：要点块列数，下面一个勾，点「开始导入」才动。
- 每个列表记住看到哪一条（最上面露出来的那条、离顶多远）和当时开着哪条，怎么回来都回到那里。
- 进列表默认打开一条：第一次进任何一个带详情的列表，第一条直接在详情里打开、选中；切「全部 / 未读 / 星标」从头看、详情换成新的第一条（你关掉了详情就保持关着）；作者目录不自动开；窗口窄到一次只显示一栏时也不自动开。打开就算读过，停不到 0.7 秒就换走的不算。到一个页面时详情直接摆好、内容淡入；只有在列表里点开一条时详情才滑进来。
- 长文的目录（知识库条目、MD 文件）：正文左边单独一栏，正文永远在原来的位置、原来的宽度；详情左右两边都放得下「目录 200 + 间距 32」时才摆出来（一般是铺满窗口时），放不下就藏起来，工具栏的目录按钮改成弹出小目录。目录停在顶上、太长自己能滑；分两级；MD 的目录第一项是文档标题；读到哪一节哪一节亮，左边细轨上一截强调色短条滑过去。点一节，文章用布局的弹簧滑过去，标题停在白块顶下面一点；滑的途中滚一下就停下交给你。
- 代码块（MD 文件、知识库条目，和 X 长文里作者贴的 Markdown，待定第 27 张）：深底代码框（c-code-bg，字 type-mono、c-code-text），换行缩进照原样、不染链接；左上角一行小字写 ``` 后面写的语言（type-caption、c-code-text，没写不出），右上角「复制」。GitHub 说明书里的长代码不折行（常有对齐过的目录树），在框里横着滑：铺到框的右边淡出去，看得出后面还有；第一行在「复制」前面就淡出，字不从按钮底下过。表格里一个词不从中间断开，放不下就横着滑。X 长文里作者贴的表格、加粗、列表也照 MD 文件的排法。

## 十二、规模

- 收藏的分类：图片、GitHub 各有自己的一套，别的来源共用一套；侧栏列当前来源用的那一套，旁边的数字是当前来源的条数。选中了一个分类再点共用同一套的来源，分类不动，点用另一套的来源到它的全部；废纸篓哪儿都有，不动。作者只属于一个来源，换来源回到全部。再点一下已经选中的来源，回到它的全部。知识库的分类是它自己的一套，不跟。
- AI 写 GitHub 项目的中文介绍（GitHub这条线第 08 张）：设置「AI 功能」功能分配里最后一行「GitHub 项目介绍」，选了模型写「新项目自动发送给所选模型，生成中文介绍并归类」，没选写「未选择模型，项目仅显示原有的简介」。选了以后有东西要说才在下面多出几行，都带状态标记、字左边对齐：以前存的「357 个项目没有中文介绍」，说明写接口费用约多少元（用本机 AI 工具、ChatGPT 的写「使用订阅中的额度，不另行收费」），按钮「全部生成」，不点不发；在写「正在生成中文介绍，还剩 N 个」〔停止〕；停住了红字写原因〔重试〕；没写成的「N 个项目未能生成中文介绍」〔重试〕。补写以前的、停住了，侧栏底部也有一行；新收的一两个自己写着，不占侧栏。
- 识别图片文字（图片文字第 01 张）：设置「AI 功能」功能分配里两行——「识别图片文字」选用什么认（Mac 自带、本地模型、本机 AI 工具、接口模型，平时是 Mac 自带），「保存后自动识别图片文字」开关（默认开）。以前同意过自动归类、同意的那句里没有图片中的文字的，「保存后自动归类」下面多一行「参考图片文字」，写「尚未允许将图片中的文字发送给「某某」，归类时不参考」，右边一颗「允许」，点了再同意一回，这一行收走。
- 图片照画面自动归类（图片页第 02 张）：设置「AI 功能」功能分配里，「自动归类」下面一行「图片自动归类」，只有一个开关（默认开），不选模型；开着语义搜索时写「在本机识别画面，有把握的才放进图片的分类」，没开时写「未开启语义搜索，图片不会自动归类」，语义搜索用着向量模型时写「「某某」不支持识别图片，图片不会自动归类」，开关照样能点。放进去的、拿不准的，样子和自动归类一样（AI 放的标记、「可能是」）。图片的「分类说明」框里提示「收哪些画面，几样之间用顿号隔开」。
- 自动做的几样各有开关（待定第 302 张）：设置「AI 功能」功能分配里，下面四样选了模型以后各多一行，只有一个开关，默认开着；说明后面写「会产生接口费用」，用本机 AI 工具、ChatGPT 的写「使用订阅中的额度」。
  - 「每日检查」下面是「每天自动检查」：「每天晚上 9 点检查」，关着写「已关闭，可在「助手」中点「立即检查」」；那张单子最上面一句后面写「自动检查已关闭。」
  - 「自动归类」下面是「保存后自动归类」：「有把握的才放进分类」，关着写「已关闭，新建分类时仍可查找适合的收藏」。
  - 「整理提示词」下面是「保存后自动识别提示词」：「有提示词的自动整理」，关着写「已关闭，可在收藏的右键菜单中选择「整理提示词」」。
  - 「GitHub 项目介绍」下面是「保存后自动生成介绍」：「新收藏的项目自动生成」，关着写「已关闭，可在项目中点「生成」」。
  - 「备份」的「自动备份」一组最下面是「每月自动演练」：「备份后随机还原一些文件，与本机比对」，关着写「已关闭，可点「立即演练」」。
- 保存后自动翻译（待定第 274 张）：设置「AI 功能」功能分配里，「翻译」选了模型以后下面多一行「保存后自动翻译」，只有一个开关（默认开），说明写「外文内容自动译为中文，会产生接口费用」，用本机 AI 工具、ChatGPT 的写「使用订阅中的额度」。有事要说才再往下多几行，写法和「GitHub 项目介绍」下面那几行一样：「正在翻译，还剩 74 条」、停住了红字写原因带「重试」、「3 条内容未能翻译」，以前存的「57 条收藏、17 条提示词尚未翻译」写共多少个字母、接口费用约几元到几元，点「全部翻译」才翻。
- 换过去的来源在这个分类里一条都没有时，列表正中写「公众号里还没有『生图提示词』」，下面一排小按钮列出哪些来源里有、各几条；哪个来源都没有就说怎么放进来。
- 侧栏的作者只放置顶的（最近收藏的在上），右边「全部作者」写着一共几位，其余都去这个目录里找，在目录里也能置顶到侧栏：最常收藏一排（右边淡出去，看得出还能往右滑）、拼音 A–Z 分组、右侧字母条、拼音首字母筛选。
- 长列表只画看得见的部分；推文一条接一条，不插日期行——滚动时顶部浮出当前日期，要找某一天用右边的时间轴或搜索。按几十万条设计：一次只装一段（最多 3000 条），滚到离边不到 600 条时往那个方向再装 1000 条、另一头卸掉 1000 条，画面不跳；复查方法：地址后面加 `?压测=100000`，快速滚动每帧不超过 16.7 毫秒。
- X 的每个列表右边都有时间轴，它就是这个列表的滚动条：一根横线是一段时间（最近 30 天每天一根，更早每月一根），平时收着，和系统的滚动条一样滚起来才在，鼠标到了右边那一条、用键盘挪上去时也在（界面整理第 02 张）；出来时也很淡，「你在这里」那根深一点、长一点，鼠标放上去像程序坞一样放大；旁边的玻璃浮条写这一段的时间和条数；点一下或按住拖，跳到那一段。
- **助手写的报告**（助手第 06 张，2026-12-30 用户照小样定）：侧栏「提示词」下面多一行「助手」，点开是写过的都列在一起的那一页，一份一行：题目、开头那段答、哪天写的用了几条。字和尺寸在令牌区「报告页」那一组。
  - 侧栏「助手」下面三样并排：每日检查、写过的报告、改动，都有图标；后两样后面写一共几份、几批，下面各列最近 8 个，没有图标，名字和上一层对齐，正在做的前面一颗小点。最下面隔开一行「废纸篓」，只放报告（助手第 10 张）。
  - 报告能重命名、在访达中显示、移到废纸篓：名单和侧栏里点右键，或者看着一份时点工具栏的「更多」。废纸篓不自动清空，一行后面「放回」「彻底删除」，最上面那句和「清空」跟收藏、提示词的废纸篓是同一个零件（`BinNote`）。
  - 一份报告左边是正文，右边一栏是凭哪几条写的。正文先答（type-report-lead，和下面空开），再分小标题说；能比的排成表，一步步的前面是灰数字，图和视频夹在说到它的那一段下面，指着视频就放。最后写没弄清的。没有卡片、没有底色块，只靠字号、空隙和表格的横线分开。
  - 每句后面的小数字是出处，和右边那一栏的号一样：灰底，指着变蓝、出一张小卡（谁说的、哪天、那句原话），点了右边打开那一条、标黄那句，这一颗一直蓝着；同一条被引了几处，右边写「2 / 5」，J K 换着看。小数字和它前面那个字、后面的标点不拆开。Esc 关掉那条，右边又是来源那一栏。
  - 右边那一栏照知识库、收藏、GitHub、提示词分开，只有一种时不写组名；点主题、提示词是去它自己那一页，「‹」回来。放不下两栏时它排在正文最后，点开的那条盖上来。原来的内容删了的写「原内容已删除」，点不开。
  - 让助手改一段：选中几个字，旁边浮出一颗「修改这一段 ⌘J」，点了光标到底下的框里，那几个字成了一颗胶囊；没打字时列三句能说的（「这里再细一点」「请核对这一段的原文」「改得简短一些」）。改的时候只有那一段变淡、慢慢呼吸，别处照看，一步步里的一步、几点里的一点也各算一段；改好了新的淡进来，底下一层 c-now 亮一下（t-lit），下面的滑到新的地方。那一段不在眼前的，滚过去看着它改。「更多」里能一处处「撤销上一次修改」，还有「在访达中显示」。
  - 正在写：写好一块出一块，从下面 report-rise 升上来，后面几条灰的在等；那时候出处还没核对，只是一个小圆点；题目下面写「正在撰写」。写好才换成数字、出「复制全文」和「更多」。人没走开的，开始写就自己换到这一页看着；走开了不拽，底下的框写着写好了。停下的留着写好的部分，写明「写到一半停下了」。
- **助手改过的收藏和分类**（助手第 07 张，2026-12-30 用户照小样定）：侧栏「写过的报告」下面是「改动」，说一句改的算一批。点开「改动」是都列在一起的那一页：按哪天分开（今天、昨天、12月28日），一批一行——前面图标，做了什么、当时说的那句，后面写改了几处、撤了几处、几处待选，没做完的先写「已停止」「未完成」。尺寸在令牌区「改动页」那一组。
  - 归过一遍类的：工具栏右边换着看四格「归好的」「新建的」「放错的」「拿不准」，后面是各几条；窄了先收起这几个数。最上面一句写看了几条、这一格几条、撤了几条，右边是「全部撤销」，撤完了是「全部再改一次」。
  - 归好的一类一组，先列三条，「还有 N 条」点开；新建的写着为什么建，一条一格图，没有图的写原文头几行；放错的写从哪一类挪到哪一类，原来是用户自己放的另列在「你自己放的」下面；拿不准的一条都不动，后面是像的那几类，点一下放进去（变强调色），再点一下拿出来，「别的」列全部分类。
  - 每一处后面两颗：标注、撤销，平时淡，指着那一行才深。撤了的留在原处变淡，写「没分类」或原来在哪，那一颗换成「再改一次」。后来又被改过的不动，提示条说几处保持原样。
  - 右边是「每类几条」：大字写尚未归类从几条到几条，下面一类一条，灰的是原来的，蓝的是新放进去的，新建的在最上面、标着「新建」。撤一处只有它自己变短，别的不跟着挪。点一条收藏时照旧在这儿打开，J K 换着看，Esc 关掉又是这一栏。
  - 正在归：说完就换到这一页，看完一趟长出几条，先来的在前，后来的接在下面，不插到上面；撤销的地方先留着，归完它出来时前面的字不挪。停下的留着归好的，写明看到第几条。
  - 指着一处写哪里不对：点「标注」，那一处下面开一格，写一句，回车或者点到别处都算写完。写好的是浅蓝底一行，前面一颗蓝底的号，点了再改，后面一颗能删；新建的那一类写在名字下面。几处写完一起交给底下的框。改好的几处自己亮一下（t-lit），不在眼前的换到那一格、滚过去；号换成灰勾、字变灰，留着照哪句改的。那一处写的始终是「最早在哪 → 现在在哪」，撤一下回到最早。拿不准的没有标注：点一下就放进去了。
  - 点名改的（「把做菜的都标星」）：照收藏的列表一条一条排，每条底下一行写改了什么、放进了哪一类；改分类、知识库、提示词的几处写在最上面，知识库、提示词的点了去看它；全是知识库同一页的，题目写着是哪一页，一行行不再重复。只改了一条的不换页，框里说一句。
- **每日检查**（助手第 09 张，2026-12-30 用户照小样定）：侧栏「助手」下面最上一行，后面写着还有几处没点，正在检查的前面一颗小点；「助手」后面也写这个数，有数时点「助手」先到这里。一直只有一张单子，看了新的一回换成新的。
  - 最上面大字写哪天，下面一句写看了几条新存的、几处可能有误。一处一行，三行字：叫什么，为什么说它不对，从什么改成什么（旧的划掉）；知识库的把变了的几个字画在句子里，下面多一行凭的哪句原话。收藏、提示词、知识库都有时各一个小标题，只有一样的不写。
  - 每一处后面两颗灰的小按钮「不改」「改」，不点不改。改了的换成标注、撤销，撤了又是这两颗；点了不改的字变淡，留一颗「放回单子」，以后不再为它提。换按钮时左边的字不挪。点左边：收藏在右边打开，J K 换着看；知识库的到那一页那一句，旁边的小卡上也有这两颗；提示词的到它自己那一页。
  - 工具栏右边是「立即检查」，还有两处以上没点的，后面一颗「N 处都改」，改完的提示条能一起撤。
  - 没选模型的写每天几点检查、检查什么，一颗「选择模型」；没有不对的写看了什么；没检查完的写为什么、多久再来。以前的单子在「改动」里，名字后面带哪天，只留改过的几处。
- **助手改过的知识库一处**（助手第 08 张，2026-12-30 用户照小样定）：主题页上点着一句说「这里写的不对」，改好了还在这一页、滑到那一句。变了的几个字垫一小块 c-kb-mark：旧的划掉、次文字色，隔 sp-6 写新的、加粗；头尾一样的不动，不从一个词、一个数中间切开，一样的不到三分之一就整句换。先垫底，再出新字，最后出小卡，各一个 dur-layout。
  - 右边是一张白底小卡（内边距 16，圆角 r-float，影子 sh-block），线牵到它题目那一行的正中：题目写为什么改，下面是谁说的、哪句原话、哪条收藏（点了去看，标黄那一句），再下面「标注」「撤销」。刚走过来只放小卡，再点一下那句话，平常的依据列在它下面；点别的句子小卡收起来，点回来又在，不再放一遍动效。撤了小卡还在，只剩「再改一次」。一栏时小卡摆在那一段下面。
  - 字没变的（换标记、挪走、拿掉）、页上没照原样写着它的，不在句子里画，旧的写在小卡上；改名、改简介的小卡写在题目下面。只管走来看的这一回：离开这一页再来，是干干净净的一页。
- **底下的框**（助手第 04、05 张，2026-12-30 用户照小样定）：每一页底下正中都浮着同一个框，搜索、跟助手说话都在这里。收着是一条 340×44 两头圆的玻璃，写「搜索、提问，或者让它整理」和 ⌘J；点进去变宽到 720、往上长，四周一圈强调色细边。右边开着详情时它在左边那一栏正中，详情盖上来、铺满时在窗口正中、抬到最底下那一条上面；图片铺开看着时不出来，页面在同一个地方写自己的东西时先让开（GitHub 首页打字时的按键提示）。知识树的根从它两边淌下去；主题页、原文页它对着正文；分支页让开右边一行行的字。
  - 按住左边的图标能拖走（展开着时最上面那一条也能按），放哪就一直在哪（记着离近的那一边多远，窗口变宽变窄都跟着），拖回原处附近自己吸回去。
  - 每一页滚到底，最后一样东西离底边都留 ask-room，框盖不着它；键盘挪到的那一条也停在框上面。
  - 打几个字，上面当场列，不用回车、不花钱：最上面一排是对得上的条件（最多两颗）和「＋来源 ＋分类 ＋作者 ＋收藏时间」，下面最多五行，收藏、知识库、提示词都在里面，搜的词标黄；题目就叫这个的主题排最前，别的主题（没有就是条目）和提示词排在收藏后面，各最多一行。放了条件的只列收藏，放着「知识库」的只列知识库。
  - ↑↓ 挑一行，回车打开；没挑，回车去看全部，右边灰字写着回车会做什么（「列出全部 32 条」「在知识库中查看」）。挑条件时名单在同一个地方，@ 开头只找作者，# 开头只找分类。
  - 点到别处就收起来，打了一半的字还在；Esc 是不要了。换页不收。
  - 打的是一句话（九个字以上、带句子的标点、或者有「怎么」「哪」「帮我」「标星」「放进」「撤回」这样的字，或者是叫它做 himind 里的一件事：「清空废纸篓」「打开备份设置」「暂停下载」），回车交给助手，不列搜到的；几个词照旧搜，哪儿都没有的回车也交给助手。放了条件的是在指定的地方找，一句话也先搜。右边灰字写「交给助手」；另一种用法总是列在最末一行、写着 ⌘↩：「搜索「…」」或「向助手提问「…」」。
  - ⌘J 到这个框来跟助手说话，页面上选中的字跟着进来，是框里一颗能去掉的胶囊；光标已经在里面时再按是收起来。没打字时，照正开着的那一样列两句能说的（开着一条收藏：「这条讲了什么」「还有哪几条讲同一件事」；停在「尚未归类」：「把没分类的归一下」；选中了几条：「给这几条放进合适的分类」）。
  - 助手在答：框收着，灰字写它在做哪一步，一道淡光（强调色到 ask-glow）绕着边慢慢走，右边是「停止」。灰字换一句时旧的往上走、新的从底下来。系统开了减弱动态效果的，光不走。
  - 答完：只指着一条、人没走开的，窗口自己打开那一条、标出它抄的那句，框收着写答了什么；只有话、指着几样、没答成的，框自己展开。改了东西的不展开，那句后面跟着一颗「撤销」，点了写「已撤销修改」；展开着的在那句答话下面。改了两条以上收藏的，换到那一批；答的话收着写不下时写「改好了 24 处」。人已经换了页、换了条，或者正打着字：什么都不动，框收着写答了什么。
  - 替你点的（助手第 13 张）：在那句答话下面一块白的里，一样一行（高 h-ask-row，和 ask-refs 同一种白块）。左边一颗说到哪一步，中间中粗写做什么。撤不回来的、要花钱的先备好：名字下面灰字写为什么要你点，右边「取消」「执行」（执行是主要按钮）；框自己展开，你走开了不展开，收着写「1 项操作待确认」。在做是呼吸的小点和「停止」；做好的写「已完成」，撤得了的换成「撤销」；没做成的，名字下面红字写原因；取消了、撤销了的名字变灰。几种样子一样高，点一下框不跳。说了就做的，框收着写答的话，后面跟「撤销」。
  - 带你去的（助手第 14 张）：说「打开备份设置」「去看小红书里标了星的」，窗口换过去，框收着写到了哪；你已经走开的不拽回来，答话下面留一行，点它就去（样子同 ask-ref）。在浏览器里打开、在访达里显示的照做，窗口不动。
  - 展开着是说过的话：你说的在右边一块浅底里，助手答的直接排在玻璃上，没拉过的最高占工具栏底下那一截的 ask-share，多了在里面滚，从你那句顶着最上面读起，自己滚过就不拽。指着几样时话里是灰色小数字（指着才变蓝），下面一块白的里一行一样，点了去看、框不收，正开着的写「正在看」。隔一小时以上再说的，上面写时间。最上面一条能拖，右边是「以前的聊天」（有收起来的才出）、「新对话」、「拉到最高」、「收起」。点到别处不收；Esc、⌘J 收。窄窗口里详情盖满时打开一条，自己收起来。
  - 展开着能拉大（助手第 17 张，2027-01-01 用户定）：按住上边（连正中那道小把手）拉高，最高到工具栏底下；左右两边拉宽，能盖到旁边那一栏上，只管不出窗口；两个上角一起拉。拉哪一边动哪一边，对面不动。拉到离工具栏 12 以内就算最高，窗口变高也跟着顶上去。双击上边在平常和最高之间换，双击左右两边回到平常那么宽，双击角都回去；右边那颗「拉到最高」「恢复高度」也是。拉成多大一直记着，话少也是那么高；窗口小了自己缩，变回去再放开。挪位置按那一条上别的地方，拉到最高的只横着挪。收着的那一小条停在哪不受影响。
  - 停在一批改动上、写好了标注的：框里多一颗浅蓝胶囊「2 处标注」，灰字「可以直接发送」，收着时也有那颗发送；再写几个字的一起交过去。在答的时候胶囊先收起来，没改成的回来等着。⌘F 是来搜的，这一回不带标注。聊天里你说的那一块列成一条条，号和页面上的一样，小字是哪一条。都改好了框收着写「照标注改好了 2 处」，有没改成的自己展开。
  - 还没给助手选模型：第一句话交出去那一下，在按钮旁边弹出来选，选好自动接着说；取消了，打的字还在。
- 从哪里打开，框里就先放好哪里的条件；条件是框里的标签胶囊（来源、分类、作者、收藏时间）。结果页标题把条件都写出来，搜到的词在名字、正文里标黄，名字里有这个词的作者排在最上面一排；全部内容的结果按来源分组，每组先给 5 条，多的在组名右边「查看全部」——只收了一个来源时（现在只有 X），搜全部直接就是它的结果，框里也不出「＋来源」。⌘F 在此页中搜索（工具栏的放大镜也是），⇧⌘F、直接点进框里是搜全部；⌘J 跟助手说话；废纸篓、作者目录、设置里没有放大镜，⌘F 搜全部。「本周」「上周」从星期一算起。
- 搜到的词在那一行上看不到时（长文正文、几行放不下的后半段、推文串后面几条、引用、视频的文字稿、原文；待定第 44 张，2026-11-28 定）：字下面、图上面（文章那种行是摘要下面）多一小段「搜到的那句」——小字（type-caption）、灰色（c-text-2）、左边一条细竖线（sh-quote-bar），最多两行，词照样标黄；从有词那一行截出来，词前面留十几个字，两头截掉的写「…」。名字、那句、接着的话、网址里看得见词的不露（每一行下面重复一遍是噪音）；搜到的是 @账号，就把它补在名字后面标黄。评论、作者简介不搜，也就不会露出来。
- 从搜索结果点开的详情（待定第 44 张，2026-11-28 定）：详情里搜到的词全标黄（和列表一样的 c-mark），一打开滚到第一处、放在看得见的正中（已经在眼前的不动；只滚一回，自己滚了就不再滚）。推文、推文串、引用、长文、公众号、Reddit、网页、笔记、视频文字稿、MD 都标；评论、作者简介、「在 himind 里」那几行不搜，也不标。推文里的视频文字稿平时收着，词在文字稿里时那张卡片自己展开。公众号、普通网页看原版时也一样标、一样滚（框里那一段标，docs/adr/0016）；看得见的字里没有、收在网页自己「展开」里的，那一块自己展开。会动的网页不标；从知识库点一句原话过来的，看定格的那一版，标得出。退出这次搜索，黄底跟着去掉。
- 按含义搜，没有就说没有（待定第 260 张）：最像的也不像，一条都不列，空状态写「没有与「…」含义相近的…」，下面写「已搜索 640 条内容，另有 46 条没有文字或尚未处理。请更换说法，或减少搜索条件。」（都有字的不写后半句）；说不准的照列，最上面一行灰字「没有完全符合的结果，以下内容比较接近」，和废纸篓那行说明一样摆。一字不差写着的、作者对得上的不看这条线，也不写这一句。
- 按意思搜图片、视频（搜索第 07 张）：开着语义搜索时，搜到的那一页工具栏上多一颗「搜什么」，换着搜文字、图片、视频、全部。「图片」「视频」后面写范围里能搜的几条，是 0 的灰着，下面一行小字说为什么（没下载的带「打开设置」到「收集」，还在算的带「查看」到「AI 功能」；图片、视频原因不一样时各一行）；数不出来时不灰着、不说话。结果里命中的那张图在行里那一格画一圈强调色的框（sh-hit），视频那一格右下角写命中的那一秒（1:04）；那张图不在行里（评论、推文串、引用里的）时，配图下面一行：一小张框着的图（hit-thumb）加一句「匹配到评论中的图片」。全部来源一起搜的结果也一样，图就在那一行里。点开详情，滚到那张图、框着它，视频从那一秒开始放。语义搜索用着接口的向量模型时搜不了画面：「搜什么」里没有图片、视频、全部，只剩「含评论」，下面一行「使用本地模型时，可搜索图片和视频画面」带「更换模型」。
- ⌘K 一个框找到任何作者、分类、条目、内容，也能直接执行操作；它管跳转和执行，和底下的框不是一回事。没打字时列对开着的这条能做的事（组名写一次它的开头，每行只写做什么、右边是平时按的键）和「操作」；打了字，名字或拼音首字母开头就对上的地方排最前（打「设置」回车是去设置），作者、分类拼音首字母找得到，搜到的内容回车打开它、列表滚到它，最后一行总是「在全部内容里搜」。知识库里对得上的主题、条目各一组，最多三个，右边灰字写在哪、哪个方向，排在分类后面、内容前面；只按字找，不为它把本地模型叫起来。各到各的，后到的插进来时已经选中的那一行还是它。两个面板一次只开一个，开一个另一个就关。

## 十三、状态

- 空：一个灰色图标 + 一句说明 + 下一步怎么做。
- 处理中：小点呼吸；失败：红点 + 「重试」；完成：点消失。侧栏底部的任务那一块只列正在进行的；上面那块「开始使用」写做完了几件，点开一件一行，做完的换成勾；点一件去设置里那一页，「收藏 GitHub 星标」去 GitHub 首页；只给少数人用的那几件（导入旧推文）在设置的「高级」露着时才列。
- 自动归类在侧栏底部那一行（快速决策和技能第 12 张）：有几条一直没归成的写「2 条自动分类失败」，点开写为什么、是哪几条、能重试；整队停着的（余额不足、额度用完……，待定第 300 张）写「自动分类已停止，还剩 12 条」，点开写「所选模型的账户余额不足（11:20 自动重试）」，下面「重试」「AI 功能设置」。一会儿就好的不写。
- 待补全（手机只交来了链接、后台没补全）：正文的位置写一句浅色说明和「打开原帖」，不画红点、不换底色；认得账号的放那个人的单字头像，不认得的放方一点的链接图标块。用插件再存一次，原地变回普通的一条。2026-12-14 起拿不全的推文不再存成这种半截的，进收件箱（已有的也搬过去了）；这里只留着给从废纸篓放回来的旧的那几条。
- 新收藏到了直接出现在列表最上面，不提示「N 条新收藏」：内容都是你自己存的，用不着提醒；滚在下面时眼前那条不动，侧栏的数字跟着变。

## 十四、要和不要

- 要：同一层级的文字只用一种字号和颜色；对齐到同一条竖线；悬停、按下、选中、禁用都做出来；交付前除了截图，逐个点过交互、看动效。
- 要：能用留白分开就不用线，能用一条发丝线就不用色块。
- 不要：给矩形单独一条边加彩色粗边；一屏出现第二个强调色；用 emoji 当图标；彩色光圈；转圈和骨架屏；把常用操作藏进菜单；正文用纯黑；在页面里写令牌之外的数值。

## 十五、界面文字

给用户看的字照 macOS 中文系统应用的写法：书面、简洁，像正式产品。「通俗」是不用术语，不等于口语（2026-11-27 用户定，起因见待定第 35、36 张）。窗口、设置、弹出窗口、提示条、悬停说明、右键和「更多」菜单、浏览器插件的提示，全都照这一节。

- **状态**写成「已……」「正在……」「……失败」「未……」：已全部下载、正在下载、已暂停、下载失败、未设置、无法连接 himind。
- **按钮和菜单**写动作，动词开头，说清点了会怎样：开始下载、以后再说、重试、移到废纸篓、打开 himind；不用单字（「补」「好」），也不用「确定」「是」。点了还要再选、再填的后面也不带省略号：管理、另存为 HTML。
- **说明**最多一两句，陈述句，不用问句，句末不加「了」「呢」「吧」「啦」。只写用户要知道的结果和能做的事；内部怎么做的（隔几秒下一个、存在哪张表里）不写，真要写放进悬停说明。
- **数字和要点**单独排，不埋在句子里：弹出窗口里写成一小块几行（图片 50 张 / 视频 9 个 / 约 285 MB），说明句只补一句后果。
- **通用功能写「内容」**：翻译、搜索、备份、入库这些各来源都能用的功能，说明里写「内容」「收藏」，不写「推文」；只有推文才有的（推文串、引用、转发）才写推文。
- **改字要一句一句过**：把用户看得到的每一句列全，放回它所在的那一屏读一遍再定写法；不许搜几个词批量替换，没搜到的不等于没问题（2026-11-29 用户定）。
- **不用的口语**：「都……了」「要……吗」「勾着的」「没……成」「弄」「搞」「去看看」「点一下」「东西」「啥」「歇着」「那边」「这条自己的」「转好的」。
- **一样东西一个叫法**，以 CONTEXT.md 为准：「媒体」只指图片和视频；X、小红书这些叫「来源」，写得出名字就写名字（「X、小红书的图片和视频」），来源多时写「所选 5 个来源」。
- 标点：中文里用全角标点；按钮、菜单、状态、提示、框里的占位字后面一律不带省略号（2026-12-01 用户定，提交前检查守着），「…」只用在截断的长文上；引号用「」，引号里再套用『』。

改前、改后的例子（照这些推敲，不是逐字照抄）：

| 改前 | 改后 |
| --- | --- |
| 都下好了 | 已全部下载 |
| 勾着的来源里的图片和视频都在资料库里了 | X、小红书的图片和视频均已存入资料库 |
| 以前没下的要补下来吗？（补 / 不补） | 下载以前未保存的图片和视频（以后再说 / 开始下载） |
| 没下成 | 下载失败 |
| 后台没开，没做成 | 无法连接后台，操作未完成 |
| 没连上 himind，打开 himind 后再点一次 | 无法连接 himind（带「打开 himind」） |
| 每样功能用哪个模型。 | 为各项功能选择模型。 |
| 外文翻译：外文推文下面点「翻译」时用它，翻成中文 | 翻译：将外文内容译为中文 |
| 还没填：接口地址、模型名、密钥 | 未设置 |
| 翻译外文推文、整理视频文字用这些模型 | 供 himind 的 AI 功能使用 |
| 这条自己的视频下到资料库就转，评论里的不自动转 | 视频下载到资料库后自动转写，评论中的视频除外 |
| 视频转文字、转文字 | 转写（2026-11-29 定，一样东西一个词） |
| 整理（视频的文字） | 校对 |
| 歇着，不占内存 | 未占用内存 |
| 把收藏里的图片和视频下载到本地 | 将收藏中的图片和视频下载到本地 |
| 选择它的数据库文件 | 选择旧服务的数据库文件（写明是谁的，不用「它」） |
| 去看看 | 管理 |
