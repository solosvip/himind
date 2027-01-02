#!/bin/zsh
# 网页在后台浏览器里的检查：打包好的网页（dist/）一页一页打开看，每个 ✓ 后面写着它防什么问题。
#   listPage.sh   窗口里的界面（index.html）接假外框，假外框读新原型的编造数据（第 1 段第 05 张工单）
#   listRows.sh   再打开一遍：X 列表每一行的样子（头像、名字、配图网格、互动数、太长收起、动图角标、图没下好先占位）（第 1 段第 09 张工单）
#   shellPage.sh  再打开一遍窗口里的界面：侧栏、工具栏、纸、详情开关、窗口变窄让位、侧栏收起和浮出（第 1 段第 08 张工单）
#   tweetDetail.sh 再打开一遍：推文详情（推文串、引用、长文、配图、评论展开收起、链接交给浏览器打开）（第 1 段第 10 张工单）
#   comments.sh   再打开一遍：删评论（悬停的垃圾桶、⌘ 点选和键盘选、只留作者本人、没删成放回来）（第 1 段第 11 张工单）
#   translate.sh  再打开一遍：翻译（外文的出「翻译」、点一次翻一组、别人的评论各自点、「译」和显示原文、列表那一行、没选模型去设置、没翻成重试，翻好一段换一段、翻到几成、断了接着翻）（第 1 段第 23 张工单）
#   translateAll.sh 再打开一遍：评论区的「全部翻译」（几条一组接着要、翻到几条、翻着时停下、全部显示原文和译文、没翻成重试）（Reddit这条线第 09 张）；autoTranslate.sh 后台自己翻的（待定第 274 张）
#   readState.sh  再打开一遍：已读和标星（侧栏和工具栏的数、行上的星星、右键和「更多」、U 和 S、换筛选、打开 0.7 秒算读过）（第 1 段第 12 张工单）
#   categories.sh 再打开一遍：分类（侧栏的分类和条数、放进分类的小面板、详情里的分类、新建改名删除撤销、拖动排序、把推文拖进分类）（第 1 段第 13 张工单）
#   categoryIcons.sh 再打开一遍：分类的图标（照名字自动配、右键「更换图标」的格子：搜、推荐、键盘挑、改名不动、恢复自动、详情和放进分类里跟着用）（待定第 32 张）
#   categoryNote.sh 接着：分类说明（右键「分类说明」贴着那一行弹出来，写上、改、点别处也存、Esc 和取消不存、没存成字不丢、删空）（快速决策和技能第 05 张）
#   wechatLook.sh 再打开一遍：公众号列表怎么排（设置「外观」里选一行一篇或大图卡片，存进后台；卡片的宽、封面比例、不叠）（2026-12-05）
#   wechatNote.sh 再打开一遍：公众号的小绿书单独成一类（侧栏紧挨公众号、卡片墙），点开是图文详情（图跟后台要、一张张翻），普通文章照旧是原版（公众号这条线第 08、19 张）
#   xhsVideo.sh 再打开一遍：小红书的视频笔记（卡片右下角写时长；点开是视频、形状照视频比例、整个露在详情里；播放器上下载、导出、删除已下载的；点了放）、详情里的文字稿（小红书这条线第 06、08 张）
#   douyinVideo.sh 再打开一遍：抖音视频详情的播放器上下载、导出、删除已下载的（抖音这条线第 03 张），详情里的文字稿（第 07 张）
#   biliVideo.sh 再打开一遍：哔哩哔哩的视频下到本机（先问下不下工具、在下、没下成能重试、下好了放）；biliEpisodes.sh 选集、点封面在线放，biliColumn.sh 专栏，biliForward.sh 转发的动态，biliNote.sh 评论（哔哩哔哩这条线第 06～11 张）
#   youtubeVideo.sh 再打开一遍：YouTube 视频详情的封面交给浏览器放、字幕当文字稿、点时间交给浏览器（YouTube这条线第 05 张）、
#     没有字幕的先问要不要下视频下载工具再转（第 08 张）；
#     嵌着放时文字稿跟着放到哪亮、跟着滚、自己滚过就停、「回到正在说的」
#   exportYouTube.sh 再打开一遍：导出 YouTube 视频（右键「导出 ▸ 视频」、没有下载；工具没下好先问、取消不导；任务条写下到几成）（YouTube这条线第 09 张）、
#     「视频 ▸」下一级挑几 p、2K 和 4K 写「要转格式」、不能转时不列、转格式时任务条写什么（第 10 张）
#   redditDetail.sh 再打开一遍：Reddit 帖子的详情（宽一点、作者和版块、帖子标签、原帖、数字、评论一层层、楼主、翻译、删评论挪到最外层、几张图翻页、视频文字稿、链接帖）（Reddit这条线第 02～04 张）
#   douyinPhotos.sh 再打开一遍：抖音的图文作品（视频卡片墙里照视频卡片画、左上角「1/N」、不浮播放圆；点开是图文详情、翻页点抖音红）（抖音这条线第 06 张）
#   wechatVideoText.sh 再打开一遍：公众号原版下面信息表「视频文字」那一行（转写、看文字稿、点时间在原版里从那一秒放；公众号这条线第 25 张）
#   livePhoto.sh 再打开一遍：图文详情里的实况图（左上角「实况」标，停上去静音放、点了带声音放、移开和翻走停下；小红书这条线第 07 张）；noteMixed.sh 几张图里夹着视频的（Instagram这条线第 03 张），noteClips.sh 它们的视频文字
#   noteRestore.sh 再打开一遍：图文详情里「从备份恢复」（打不开的图、视频笔记的视频只在备份里时盖替换图和按钮、居中、点得到、右键多一项；点了几张一起恢复、取回来当场换成图）（待定第 163 张）
#   stats.sh      再打开一遍：设置的「统计」（收藏各时间段、最近 30 天、各来源、整理、收藏最多的作者，数和假后台对得上、表对齐、没读到写「—」）（统计页第 01 张）
#   autoFiling.sh 再打开一遍：AI 自动放进分类的（详情胶囊上的小标记、点了确认、移出去；侧栏底部「自动分类失败」）（快速决策和技能第 12 张）
#   reasons.sh 再打开一遍：为什么收（详情最底下那一条里加、去掉、新建、撤销；设置里管原因表、AI 自动填写打开前先问）（快速决策和技能第 14 张）
#   infoBar.sh 再打开一遍：详情最底下那一条「我记的」怎么摆（钉在底、一行放下、放不下左右滑、提示条在它上面、每个来源都有）（界面整理第 03 张）
#   finds.sh 再打开一遍：新建分类以后在尚未归类里找（最上面那块卡片：先问、查找、进度、停止继续、查看、全部放入和撤销、出错重试；
#     分类自己那一页也有一块、两处联动）（快速决策和技能第 15 张）
#   subcategories.sh 再打开一遍：子分类（侧栏缩一格、上一层连子分类一起算、新建和移到、两种删法和撤销、拖着换位置、详情和放进分类的面板、⌘K 里写整条路）（快速决策和技能第 09 张）
#   unsorted.sh 再打开一遍：尚未归类（侧栏那一行和数、只列一个分类都没进的、放进分类那一条马上离开和撤销、处理完的空状态）（待定第 31 张）
#   authors.sh    再打开一遍：作者（侧栏的作者、置顶、作者页和资料卡、从行和详情点进去、作者目录：筛选、排法、字母条）（第 1 段第 14 张工单）
#   trash.sh      再打开一遍：废纸篓和撤销（删掉以后开下一条、⌘Z 和提示条的撤销是同一份、「查看」、废纸篓里只有放回和彻底删除、清空先确认）（第 1 段第 15 张工单）
#   multiSelect.sh 再打开一遍：多选（⌘ 点、⇧ 点、⌘A、框选，批量工具栏和详情里叠起来的卡片，批量标记、分类、废纸篓一次撤销，右键没选中的那条）（第 1 段第 16 张工单）
#   copyPath.sh 再打开一遍：复制路径给 AI（行上、详情最底下那一条、菜单、多选、⌘C，只存了链接的不复制）（第 1 段第 17 张工单）
#   startList.sh 再打开一遍（?start）：侧栏下面的「开始使用」清单（做完几件、点开六件、点一件去设置、回来勾上、关掉和撤销）（第 1 段第 36 张第二件）
#   export.sh   再打开一遍：导出整条收藏（三处菜单的「导出」和下一级、默认直接导进「下载」、每次询问时弹面板点取消什么都不做选了记下来、
#               导完的提示和打开文件夹、几条时的任务条和取消、后台不收说为什么、设置里的文件夹找不到退回「下载」）（媒体下载第 04 张、下载与导出「导出放哪」）
#   mediaFiles.sh 再打开一遍：整条、几条的单独下载和删除（菜单照下没下写、正在下载和下完的提示、没下成重试、删除不确认能撤销、几条排进后台慢慢下）（下载与导出第 03 张）
#   imageViewer.sh 再打开一遍：看大图（点详情里的图放大、比例不变，左右翻到头停住、两指轻扫一次一张，Esc 空格点深色关掉，存 WebP、PNG，图打不开能重试）（第 1 段第 20 张工单）
#   lostMedia.sh 接着：不下载的图从原网站显示，原网站拿不到的画「原图已不可访问」「原视频已不可访问」（列表、详情、看大图）（媒体下载第 01 张）
#   videoDownload.sh 接着：视频播放器（在线放原网站那档、拿不来的替换图、「⋯」里的清晰度和下载各档、在下和下好了、没下成、换清晰度接着放、同一时间只放一个、列表里原地放）（媒体下载第 03 张，待定第 26 张）
#   playerControls.sh 接着：视频播放器的控制栏什么时候收（停两秒、移出去、正在用不收、停着不收、全屏里箭头跟着藏）（待定第 26 张）
#   detailMenu.sh 接着：详情里点右键（空白处是这一条的菜单、和「更多」一样，图上多看大图和导出图片，视频上多下载视频、导出视频，链接和选中的字上照旧是系统的）（待定第 48 张）
#   exportImage.sh 接着：导出一张图照设置里的导出放哪走（每次询问弹面板、选的记下来、取消不导；直接存进定好的文件夹；找不到了退回「下载」）（下载与导出「导出放哪」）
#   exportVideo.sh 接着：导出一个视频的一档（视频上右键、播放器「⋯」的「导出视频 ▸」各档、任务条写「正在导出视频」能取消、
#     导完说导到哪、在访达中显示、没导成说原因）（下载与导出第 04 张）
#   viewerFiles.sh 接着：一张图、一个视频的单独下载和删除（图上右键照下没下写、看大图右上角下载和导出两颗、勾点了删、撤销、翻图不闪、没下成重试、视频的删除已下载的视频）（下载与导出第 03 张）
#   transcribe.sh 接着：详情里视频的「转写」（没设好去设置、排着在转几成、转好的原文收起展开、几个视频各一份、没转成重试）（视频转文字第 01 张）；pictureWords.sh 图片文字那一行和右键复制
#                 列表多选「更多 → 转写」（几条一起排上、说跳过几个转过的、没设好去设置、没视频的没有这一项）（第 04 张）
#   searchPanel.sh 再打开一遍：关键词搜索（放大镜和 ⌘F 在这一页里搜、⇧⌘F 搜全部、条件胶囊、挑作者分类时间、结果页标题和条数、标黄、「‹」一步步退）（第 1 段第 18 张工单）
#   askBar.sh   底下的框：停在哪、边打边列、↑↓ 和回车、拖走再拖回来、提示条碰到和图片铺开时怎么让（助手第 04 张）；说一句、选模型、答完怎么动、展开说过的话（第 05 张）；assistantReport.sh 写的报告（06），assistantEdits.sh 改过的收藏和分类（07）
#   assistantKnowledge.sh 助手改知识库的一处：走到那一句，旧的划掉、新的挨着写，旁边一张小卡（助手第 08 张）；assistantCheck.sh 每日检查那张单子（第 09 张）；assistantKeep.sh 存到知识库：先说看法、一句句聊、写成一页（知识库第 42 张）
#   semanticSearch.sh 再接着：按意思搜（打开了语义搜索时搜到的那一页多一颗「搜什么」：文字、图片、视频、全部，含评论，正在准备、排好的一串、没有时间轴，关掉又是关键词搜索）（搜索第 05 张）
#   semanticMedia.sh 接着：按意思搜图片、视频（「搜什么」里的数和灰着、为什么灰着去哪设，行里框出命中的那张、视频写第几秒、命中评论里的图写一句，点开滚到那张、展开评论、从那一秒放）（搜索第 07 张）
#   searchAll.sh 接着：全部来源一起搜（?sources=all：没有来源胶囊时回车是全部来源、同一副骨架、名字后面写来源、点开去自己来源的详情、名字去自己那个来源的作者页、挑了来源照它自己的列表）（搜索第 08 张）
#   commandPalette.sh 再打开一遍：⌘K（打地方的名字、拼音回车去那里，对开着的这条做事，作者、分类拼音首字母，搜到的内容打开、列表滚到它，在全部内容里搜，和底下的框一次只开一个）（第 1 段第 19 张工单）
#   articles.sh 再打开几遍：文章页（公众号、Reddit、网页：文章一行、阅读页、重新生成、网页没有作者、铺满时按 J 翻）（第 1 段第 31 张工单）
#   webOriginal.sh 再打开一遍：普通网页的原版（钉住的顶栏底栏、盖满屏的弹窗、比详情宽的整个缩小、「原版 | 正文」切换、没存成的说为什么、打不开的图、视频、按键）（网页这条线第 03 张）
#   webShared.sh 再打开一遍：网页的翻译（只在「正文」里）和原版里只在备份里的图（占位、「从备份恢复」、缩小着时位置对不对）（网页这条线第 06 张）
#   originalMarks.sh 再打开一遍：从搜索结果点开公众号、网页，原版里搜到的词标黄、滚到头一处（图没到齐先不滚、自己滚走了不拽回来）（待定第 242 张）
#   webLive.sh 再打开一遍：会动的网页（一打开自己动、能暂停、框和详情一样高、放不动的照旧看定格的）（网页这条线第 09 张）
#   sourceGrid.sh 再打开两遍：侧栏最上面那几格来源（一排四格、对齐、悬停说明、键盘、没收过的不占格）和分类那几行平时收着的数字（界面整理第 04 张）
#   notes.sh    再接着：图文页（小红书、Instagram：卡片墙、↑↓ 按眼睛看到的走、详情两种排法、轮播一次一张、看大图、评论）（第 1 段第 32 张工单）
#   media.sh    再接着：视频和文件页（视频网格、播放区停在顶上跟着缩、文字稿、本机的在访达中显示、文件一行和排法、PDF、MD 写法和目录、拖文件进窗口）（第 1 段第 33 张工单）
#   tasks.sh    设置里的本地处理和本地模型（第 1 段第 34 张工单）；knowledgeUnder.sh 知识库里等着放的几页、一个主题归在另一个下面；knowledgeSheet.sh 主题页改一段的框
#   knowledge.sh 知识树、分支页、左栏；knowledgeFirst.sh 一个主题都没有时；knowledgeStates.sh 没开、在取、空着；knowledgeWhole.sh 样样齐全的主题页；knowledgeVerdict.sh 开头写了结论的；knowledgeRows.sh 一行一件事
#   knowledgeTopic.sh 主题页；knowledgeUses.sh 相关资源；knowledgeOriginal.sh 看原文哪句能信；knowledgeEdit.sh、knowledgeMove.sh 在页上改内容；knowledgeRename.sh 改名；knowledgeFind.sh 找
#   knowledgeSave.sh 存到知识库的入口和重新拆解；knowledgeSettings.sh 拆解方向；knowledgeKeys.sh 只用键盘；knowledgePaper.sh 每种纸上看不看得清；knowledgeText.sh 字压不压；knowledgeSteps.sh 按存入顺序看
#   knowledgeLibrary.sh 列表和条目页；knowledgeIdeas.sh 选题写没写过；knowledgeUpdates.sh 待归类和最近更新；knowledgeWalk.sh 走过去退回来；knowledgeGrown.sh 一条收藏长到哪；knowledgeSources.sh 左边的来源
#   partsPage.sh  设计规范页（design.html）：用真鼠标、真键盘按一遍公用零件（第 1 段第 07 张工单）
#   partsFloat.sh 设计规范页：菜单、右键菜单、下拉选择、悬停说明；partsFeedback.sh 提示条和确认框（同一张工单）、弹出窗口、勾选框、进度条（第 34 张工单）
#   settingsPage.sh 设置：侧栏分组、每一页的留白和写法、资料库、关于（第 1 段第 21 张工单；分组照界面整理第 07 张）
#   settingsWidths.sh 设置：各种窗口宽度、侧栏收起和浮出、灰底上的控件、减少动态效果、外框重开网页落回原来那一页（从上面那个分出来的）
#   collectPage.sh 设置「收集」：从哪里存进来、来源总表里打开就存、没下成的重试、图片清晰度（界面整理第 07 张）
#   webDotSettings.sh 设置「收集」里的网页圆钮（网页这条线第 04 张）
#   settingsFirstLook.sh 接着：设置的一页刚进来（数据回来再露、再进来照上次的画、后台慢时先露、不误弹「备份完成」）（待定第 76 张）
#   importOldTweets.sh 接着：设置「资料库」里的导入旧推文（选文件、取消、选错了说为什么、进度、暂停接着、导完说添了几条）（第 1 段第 35 张工单）
#   mediaDownload.sh 接着：设置「收集」里的下载图片、下载视频两列（总开关、按来源勾、做不到的、关着清晰度变淡、没存上退回）（媒体下载第 01 张）
#   backfill.sh 接着：设置「收集」里「下载状态」的补下载（几张未下载、立即下载、补不补的弹窗、进度圈、暂停、在等）和关掉时删不删已经下好的（媒体下载第 02 张）
#   exportPlace.sh 接着：设置「资料库」里的「导出」一组（导出到：下载、每次询问、其他文件夹弹面板选文件夹、选的排最前面写路径、没存上退回）（下载与导出「导出放哪」）
#   shortcuts.sh 再打开一遍：设置「快捷键」（「?」打开、改键后新键管用旧键不管用、悬停说明跟着写、撞键先问、系统占着的不给用、恢复默认、没存上退回、不管哪一步下面的行都不动）（待定第 40 张）
#   decisionModels.sh 设置「模型」里的决策模型：选服务商自动填、测试、发给哪一家先要同意、同意过的不再问、只给自动归类用（快速决策和技能第 10 张）；vectorModels.sh 向量模型和语义搜索选用哪个（待定第 303 张）
#   imageModels.sh 设置「模型」里的图片生成模型：官方接口替用户填价格、点一下「试画一张」只画一张、画着画好没画成都在一格里（GitHub这条线第 09 张）
#   localTools.sh 设置「模型」里的本机 AI 工具：功能分配里选本机工具的哪个模型（各功能各选各的）、测试、找不到了、一个都没找到、重新查找（本机 AI 工具第 10 张）
#   chatgpt.sh  设置「模型」里用 ChatGPT 订阅（本机 AI 工具一组最前面）：登录交给浏览器、头一回弹说明只弹一回、功能分配选它和它的模型、额度用完只说额度、那一行只有「测试」、登录失效、取消（本机 AI 工具第 11 张）
#   transcribeSettings.sh 设置「AI 功能」里的「视频转写」一组（用什么转、填服务的窗口、测试不通标红哪一项、密钥留空不动、本机模型没下好说差什么、后台没开）
#     （视频转文字第 01、03 张），视频下载工具那一行（YouTube这条线第 08 张）
#   sharing.sh  设置「给其他 AI 用」：默认关、打开后接口地址和添加程序、添好了列出要填的几样（每个模型写干什么的）、复制密钥问后台要、删除先问、端口被占、后台没开（本地模型共享第 03 张）
#   localModels.sh 接着：设置「模型」里的本地模型（平时也露出来、语义搜索、本地语音识别、识别图片文字三行；下载前先问、暂停接着、没下成写为什么和重试、下好了写模型在不在内存里、关掉时问删不删、删掉下到一半的）（搜索第 04 张）
#   localQueue.sh 接着：设置「AI 功能」里的处理进度、处理方式（平时也露出来、写处理了几条和还剩多久、现在开始和暂停）、列表右键「现在处理」（语义搜索开着才有、几条一起排）（搜索第 06 张）
#   inbox.sh    再打开一遍：收件箱（侧栏齿轮右边的图标和条数、自己一页、在 Chrome 中打开、移出和撤销、存好了自己移走）（公众号这条线第 09 张）
#   phone.sh    设置「收集」里 iPhone、Telegram 两页的开关、几种情况怎么说、二维码（第 1 段第 25 张工单）；githubStars.sh 是 GitHub 星标那一页（GitHub这条线第 07 张），higithubImport.sh 是从 HiGitHub 导入（第 06 张）
#   promptGather.sh 收藏菜单「整理提示词」、设置那一行；promptWall.sh 图片墙、promptFilms.sh 视频和前端、promptTexts.sh 文字、promptEdits.sh 改和废纸篓、promptSets.sh 合集、promptChinese.sh 外文看中文
#   projectIntros.sh GitHub 项目的中文介绍；projectCover.sh 换封面、projectRedraw.sh 重做封面；projectRelated.sh 相近的几个；projectHome.sh 首页；
#   projectEdit.sh 自己改介绍；projectArchive.sh 归档；githubTags.sh 设置「GitHub」的标签表，projectRework.sh 那一页的重新整理；categoryShelf.sh 停用分类、星标的同步记录；projectStart.sh 第一次收星标
#   backup.sh   接着：设置「备份」（设密码输两遍、勾抄下来、选文件夹添加、立即备份的进度和结果、硬盘没连着、移除先问）（第 1 段第 27 张工单）
#   backupRemote.sh 接着：添加服务器或 NAS、对象存储（每种只摆要的几项、换服务商、测试连接说哪一项错、添加先连一次、钥匙不留在网页里）（第 1 段第 28 张工单）
#   backupSchedule.sh 接着：备份方式（什么时候备份、每天几点、只在插电时、下次几点、3 天没备份成标黄）和历史版本（新的在前、读不到再试、几个地方先问哪个）（第 1 段第 29 张工单）
#   backupDrill.sh 接着：恢复演练（每月一次、现在演练、演练时都说在演练、做完说结果、没通过标黄、几个地方先问哪个、正在备份时点不了）（第 1 段第 30 张工单）
#   backupPassword.sh 接着：改备份密码（旧密码、新密码两遍、勾抄下来，旧密码不对红字，换到哪个，没连着的还是旧密码、插上备份时换好）（第 1 段第 30 张工单）
#   restore.sh  接着：从备份还原（平时排最下面、新 Mac 排最上面，选在哪、输密码、找备份说哪一项错、开始以后别的几组变淡，整页重开落回备份页、暂停接着、断了标黄、做完核对过）（第 1 段第 30 张工单）
#   tidy.sh     再打开一遍：设置「备份」里的整理备份（备份页那一行、四类、筛选、全选、原网站没了的不跟着删、确认、进度、撤销、立即删除、5000 处不卡）（备份整理第 04～07 张）
#   twoMacs.sh  再打开一遍：两台 Mac 往同一份备份里写（备份页问另一台还用不用、已不用先问一句、没成说为什么；还原时有两台的多一行挑哪台，逐像素量）（备份整理第 02 张）
#               已不用时那台多存了的先列出来、确认就并入这台，读不到说为什么（备份整理第 11 张）
#   imeKeys.sh  再打开一遍：拼音打到一半按的 ↩、Esc（WebKit 拼完那一下按键编号 229）：改分类名、底下的框、⌘K、窗口、设置的搜索框和弹出窗口都当没按（待定第 142 张）
#   restoreDetail.sh 再打开一遍：详情里「从备份恢复」（替换图上那一行居中、点了几处一起在恢复、取回来当场换图、硬盘没连上写等哪个、没成能重试）（备份整理第 10 张）
#   restoreArticle.sh 再打开一遍：公众号原版里「从备份恢复」（只在备份里的图照原图大小占位、替换图一像素不差盖在上面、占位的不进看大图、取回来不跳、硬盘没连上写等哪个）（待定第 154 张）
#   wordingPage.sh 两页上的写法：中英文之间空一格、快捷键的写法、日期（同一张工单；知识库那几页是第 34 张加的）
#   longList.sh   X 的长列表：1 万条只画看得见的几十行，往上往下接着装画面不跳，换页回来摆回（第 1 段第 09 张工单）
#   listBrowse.sh X 列表换着看：进来自动打开第一条、↑↓ J K、空格、↩、滚进眼里停在哪、换一条时详情的动效（同一张工单）
#   timeRail.sh   X 列表右边的时间轴和滚动时浮出的日期：分段、放不下并成年、放大、点和拖跳过去、↑↓ 一段段跳、滚轮、窄窗口（同一张工单）
#   firstRun.sh   第一次打开 himind（?first）：只问资料库放哪，默认「文稿」、换位置、网盘劝阻、点「继续」进主界面（第 1 段第 36 张）
#   pluginGuide.sh 安装浏览器插件的引导：第一次打开的第二屏（一步一步装好、稍后再装），设置里打开、关上，要重装时，最小窗口，减少动态效果（插件跟着himind走第 04 张）
#   listScale.sh  X 列表接 10 万条：快速滚动不露白不卡、时间轴跳到第 9 万多条 0.09 秒内到位且不跳、一路滚到最早一条、滚得再远也只装着一段（同一张工单第五段）；
#                 量的是速度，不在下面那几串里：工具/跑检查.py 的「网页规模」等机器空下来单独跑它（HIMIND_SCALE=100000）
#   compareMain.sh 最后：截图对比，和 main 上的正式版比，列出这次改了哪几页的样子（docs/adr/0010，第 08 张工单）
# 先 npm run build；npm run check 会先打包再跑它。临时文件只在 /tmp，通过了就删；没通过时留一张截图在那里。
# HIMIND_SCALE=条数：只跑 listScale.sh，假外框接这么多条（工具/跑检查.py 的网页规模是 100000；百万条是 1000000，按需跑、发布前必跑，第 1 段第 38 张工单）。
set -euo pipefail

here=${0:A:h}
web=${here:h}
repo=${web:h}
[[ -f $web/dist/index.html ]] || { print -r -- "✗ 没有 dist/index.html，先 npm run build"; exit 1; }
# 后台浏览器的名字带上工作区的名字：几个工作区同时跑，用同一个名字会互相抢页面、成片没过（2026-12-22 撞到过）
session=${AGENT_BROWSER_SESSION:-himind-web-${${repo:t}#himind-}}
# 检查里的「今天」定在一天，编的日子才总写成一个样；开页带 ?today=2027-01-03 就是跨了年（clock.js；和 main 比的截图，两边也都是这一天）
export AGENT_BROWSER_INIT_SCRIPTS=$here/clock.js
work=$(mktemp -d /tmp/himind-web-check.XXXXXX)
source $here/lib/serve.zsh
browser_open=""
# 按了 Esc 就把页面叫回前台：这个无界面的浏览器里，Esc 没有哪里接住时，系统会把窗口藏起来，页面从此一直算在后台、不再画新的一帧，
# 同一个浏览器里后面几串也跟着：看得见才去问后台的不问了，动画停着不走完（待定第 143 张，2026-12-14）
# 让页面过两帧（settle）：「窗口改大小」「滚动了」这两种事，改的当下不发，到下一帧才发；CI 虚拟机里的无界面浏览器出帧又慢又稀，
# 压着的这一下能晚到几百毫秒。ab 在改窗口大小、按 Esc 叫回前台以后自己过两帧。页面藏着时不出帧，最多等 2 秒。
# 开菜单、面板之前不用等：贴着的那一处没挪、窗口大小没变就不收（待定第 165、246 张，parts 的 useShut）
settle() {
  local frames="new Promise((done) => { requestAnimationFrame(() => requestAnimationFrame(() => done(true))); setTimeout(() => done(false), 2000); })"
  AGENT_BROWSER_SESSION="$session" agent-browser eval "$frames" >/dev/null 2>&1 || true
}
# 窗口的界面都带着 ?rush 开：假后台里会自己往下走的活（转文字、下载、备份……）一步不等。要看中间那一步的，先用 __fakeShell.pace 停住，
# 看完放一步（src/bridge/lib/fake/pace.ts），别靠它在那一步多停一会儿：机器一忙，检查来晚了就看不到（v0.4.675）
pace=window.__fakeShell.pace
rushed() {
  local page=${1%%\#*} rest=""
  [[ $1 != *\#* ]] || rest="#${1#*\#}"
  if [[ $page == *\?* ]]; then print -r -- "${page/\?/?rush&}$rest"; else print -r -- "$page?rush$rest"; fi
}
# 「等页面变成这样再往下」等满时限也没等到：照旧往下走，对不对由后面那条检查说；但印一行 ✗，这一串算没过（印了 ✗ 就算，见 run_chains）。
# 那几句都带着 >/dev/null || true，等错了东西没人知道：每回白等二十五秒，检查照样过，整份慢一倍也看不出为什么（2026-12-23）。
# 所以印到这一串的记录里（aloud，开跑前记下的），不跟着那一句的输出丢掉
in_vain() { [[ -z ${aloud-} ]] || print -r -u $aloud -- "✗ 白等了一回：等满时限也没等到 ${*[2,-1]}"; return 1; }
ab() {
  # 找靠赶时间的检查：HIMIND_WEB_SLOW=2 时每一句之前先等 2 秒，照机器很忙时来，不该有一条没过（平时不开，整套要几个小时，点名跑）
  [[ -z ${HIMIND_WEB_SLOW-} ]] || sleep $HIMIND_WEB_SLOW
  if [[ $1 == open && ${2-} == */web/index.html* ]]; then set -- open "$(rushed "$2")" "${@:3}"; fi
  if [[ $1 == wait ]]; then AGENT_BROWSER_SESSION="$session" agent-browser "$@" || in_vain "$@"; return; fi
  AGENT_BROWSER_SESSION="$session" agent-browser "$@" || return
  if [[ $1 == press && $2 == *Escape* ]]; then AGENT_BROWSER_SESSION="$session" agent-browser tab t1 >/dev/null 2>&1 || true; settle; fi
  if [[ $1 == set && $2 == viewport ]]; then settle; fi
}
# 管排队的自己不开浏览器；分给几台机器跑时（GitHub 上）机器是新的，没有上回留下的，也不比截图（compareMain）：用不着关的不去关，每关一回要零点几秒
drives=""
[[ -z ${HIMIND_SCALE-}${HIMIND_WEB_QUEUE-} ]] || drives=1
fresh=${HIMIND_WEB_SHARE-}${HIMIND_SHOTS_PART-}
[[ -z $drives || -n $fresh ]] || AGENT_BROWSER_SESSION="$session" agent-browser close >/dev/null 2>&1 || true
cleaned=""
cleanup() {
  local result=$?
  # 出错时 ZERR、EXIT 都会叫到这里，只清理一次。命令替换里的命令出错时，ZERR 也会在那个子 shell 里叫到这里：
  # 那时不清理，不然浏览器、网页服务先被关掉，后面的出错说明全是乱的
  (( ZSH_SUBSHELL == 0 )) || return 0
  [[ -z $cleaned ]] || return 0
  cleaned=1
  # 出错收尾时先说停在哪一句，一层层往外（待定第 166 张：CI 里网页那一路半路退出，整段没有 ✗，看不出是哪一句出的错）
  if (( result )); then
    local at
    for at in ${funcfiletrace[@]}; do
      [[ $at == *:<-> ]] && print -r -- "停在 ${${at%:*}:t} 第 ${at##*:} 行（退出码 $result）：$(sed -n "${at##*:}p" "${at%:*}" 2>/dev/null | sed 's/^ *//')"
    done
  fi
  # 被中途打断（CI 到点、按了 Ctrl-C）：管排队的停掉各个浏览器（它们各自收拾自己的浏览器和网页服务），浏览器停掉正在跑的那一串
  if (( ${+web_pid} )); then for p in ${(v)web_pid}; do kill $p 2>/dev/null || true; done; fi
  [[ -n ${chain_pid-} ]] && { kill $chain_pid 2>/dev/null || true; }
  # 被停掉时把正在跑的那几串已经写下的记录印出来：CI 到点（40 分钟）被停掉时，看得出卡在哪一串的哪一步
  if (( ${+web_pid} && result )); then
    for f in $work/*/领走/*(N); do
      [[ -e ${f:h:h}/结果/${f:t} ]] && continue
      print -r -- "━ 网页「${$(<$f)// /、}」没跑完，已经印出来的："
      cat ${f:h:h}/记录/${f:t} 2>/dev/null
    done
  fi
  if (( result )) && [[ -n $browser_open ]]; then
    browser_open=""
    failure_scene "$work/没通过时.png"
  fi
  [[ -n $server_pid ]] && { kill $server_pid 2>/dev/null || true; wait $server_pid 2>/dev/null || true; }
  [[ -z $drives || -n ${HIMIND_SHOTS_PART-} ]] || AGENT_BROWSER_SESSION="$session" agent-browser close >/dev/null 2>&1 || true
  # compareMain.sh 截图单开的那个
  [[ -z $drives || -n $fresh ]] || AGENT_BROWSER_SESSION="$session-shots" agent-browser close >/dev/null 2>&1 || true
  # 通过了就不留临时文件（里面只有指向 dist、新原型的链接和服务器日志）；没通过的、有串第一回没过的（偶发）留着看截图和记录
  (( result )) || [[ -e $work/有没过的 ]] || [[ $work != /tmp/himind-web-check.* ]] || rm -rf -- $work
}
# 没通过时的现场：截一张图（$1 存在哪），印出页面的样子和报过的错
failure_scene() {
  ab screenshot "$1" >/dev/null 2>&1 && print -r -- "没通过时的截图：$1"
  print -r -- "没通过时的页面：$(ab eval "JSON.stringify({page: location.pathname, rows: document.querySelectorAll('.item-row').length, status: document.querySelector('[role=status]')?.textContent ?? null, fake: window.__fakeShell && {loaded: window.__fakeShell.loaded, problem: window.__fakeShell.problem, online: window.__fakeShell.online, sent: window.__fakeShell.sent.length}, body: document.body.innerText.slice(0, 200)})" 2>&1)"
  print -r -- "页面报错：$(page_errors 2>&1 | head -20)"
}
trap cleanup EXIT
# 停止信号（CI 取消、Ctrl-C、检查入口停整棵进程树）收拾完就退出：zsh 用字符串设的处理跑完会接着往下跑，
# 浏览器会接着领下一串、新开浏览器，管排队的会开始「再跑一回」（2026-12-02 试出来的）
trap 'cleanup; exit 130' INT
trap 'cleanup; exit 143' TERM
trap cleanup ZERR
zmodload zsh/datetime
# 过了一条。HIMIND_WEB_CLOCK=1：后面写离上一条隔了几秒，找慢在哪一步用
passed_at=$EPOCHREALTIME
passed() {
  if [[ -n ${HIMIND_WEB_CLOCK-} ]]; then printf '✓ %s［%.1f 秒］\n' "$1" $(( EPOCHREALTIME - passed_at )); passed_at=$EPOCHREALTIME; else print -r -- "✓ $1"; fi
}
# 没过一条：这一串就停在这里（后面的多半接着它）。HIMIND_WEB_KEEP_GOING=6：印了 ✗ 接着往下走，第 6 条才停，
# 换机器、换浏览器时一趟看全哪些没过，每条留一张截图；印过 ✗ 的那一串照样算没过
missed=0
miss() {
  print -r -- "✗ $1"
  (( ++missed < ${HIMIND_WEB_KEEP_GOING:-1} )) || return 1
  ab screenshot "$HIMIND_WEB_SHOTS/没过-${queue:t}-$web_chain_id-$missed.png" >/dev/null 2>&1 && print -r -- "  截图：没过-${queue:t}-$web_chain_id-$missed.png"
  return 0
}
check() {
  local name=$1 expression=$2 output
  output=$(ab eval "$expression" 2>&1) || { miss "$name：$output" && return 0; return 1; }
  [[ "$output" == "true" ]] || { miss "$name：实际 $output" && return 0; return 1; }
  passed "$name"
}
# 等到条件成立（结果要正好是 true）；超时就和 check 一样报出实际值。
# 刚开页、刚点过、要等后台回话才画出来的（侧栏的来源和作者那一节等计数和作者名单回来，阅读页各段等阅读页回来）一律用 expect：
# 本机快、check 也过，CI 虚拟机慢会先查到半截（2026-11-18 第 31 张工单的 PR 连着撞了三回）。check 只查当下就定了的。
# 等到了再查一遍（页面自己盯，隔两帧查第二遍，见 lib/checks.zsh 的 watched）；第二遍又不成立了，接着等，前后最多 25 秒。
# 机器慢时条件会先成立一瞬：按下键、状态已经换了，动画晚一拍才开始，正好在那一瞬看到，紧接着查就看到动画在放
# （2026-11-19 PR #96 的 CI：「退出铺满」等完 0.03 秒就报没成立）。本来就不该成立的，照旧等满再报
# 两回都成立就算过，不再让 check 查第三回：第三回只会撞上刚开始动的别的东西（待定第 06 张：前面一步弹的提示条停满 4 秒，
# 正好在两回之后那 0.1 秒里开始淡出，「页面停稳了」那一下又不成立，等了 1 秒多就报没过）。等满了还不成立，才让 check 印出实际值
expect() {
  local deadline=$((SECONDS + 25))
  watched "$2"
  until [[ $(ab eval "$REPLY" 2>/dev/null) == true ]]; do
    (( SECONDS < deadline )) || { check "$1" "$2"; return; }
    sleep 0.1
  done
  passed "$1"
}

# 等一个值连着 0.6 秒不变再往下走（前一步慢半拍的请求都发完了、动画和焦点都停稳了），最多等 25 秒，等不到也往下走、让后面的检查报。
# 「先记下数、做一步、再数」的检查，记数前先等它：机器挤时前一步的请求晚到，落在记数之后，就多数一个（待定第 86、87 张，2026-12-02）
steady() {
  local key=__steady_$RANDOM
  ab wait --fn "(() => { const v = String($1), s = window.$key ??= { v, at: performance.now() }; if (s.v !== v) { s.v = v; s.at = performance.now(); } return performance.now() - s.at >= 600; })()" >/dev/null 2>&1 || true
}

# 页面上出过的错（脚本报错、没接住的出错）
page_errors() { ab --json errors | python3 -c 'import json, sys; print("\n".join(e["text"] for e in json.load(sys.stdin)["data"]["errors"]))'; }
# 这一页到现在一条错都不许有
no_page_errors() {
  local errors
  errors=$(page_errors)
  [[ -z $errors ]] || { miss "$1：页面报错了：$errors" && return 0; return 1; }
  passed "$1：页面没报错"
}
# 提示条平时停 4 秒就走。电脑忙时一句命令要好几秒才回，去看时它已经走了，再等也等不到（待定第 217 张：近一周 11 回）。
# 检查里从下面两个函数开的页让它停 45 秒，产品照旧 4 秒（浏览器偶尔一句命令卡满 30 秒才回，停 15 秒不够）；量它自己几时走的在零件页（partsFeedback.sh），不从这里开。
# 要等上一批都收起来再往下看的，叫一声 window.__dropToasts()，不干等
long_toasts="(() => { const real = window.setTimeout, due = [];
  window.setTimeout = (run, ms, ...rest) => {
    if (ms === 4000) due.push(run);
    return real.call(window, run, ms === 4000 ? 45000 : ms, ...rest);
  };
  window.__dropToasts = () => { due.splice(0).forEach((run) => run()); return true; }; })();"
# 打开窗口里的界面（index.html 后面接的是假外框认的参数，见 src/bridge/lib/fake/fakeShell.ts），等假外框装好数据，装上检查用的小工具（$S）
open_shell() {
  ab open "http://127.0.0.1:$port/web/index.html$1" >/dev/null
  browser_open=1
  ab wait --fn "window.__fakeShell?.loaded === true && !!document.querySelector('.win')" >/dev/null 2>&1 || true
  # 全部来源都放出来的那种页：侧栏的来源等计数回来才列全，抢着去点会点个空
  [[ ${1-} != *sources=all* ]] || ab wait --fn "document.querySelectorAll('.sb-nav [data-source]').length > 1" >/dev/null 2>&1 || true
  ab eval "$long_toasts$(cat $here/shellHelpers.js)" >/dev/null
}
S=window.__shell
source $here/lib/designPage.zsh
source $here/lib/viewerPage.zsh
source $here/lib/settingsPage.zsh; source $here/lib/tidyPage.zsh
source $here/lib/shares.zsh; source $here/lib/sections.zsh
source $here/lib/checks.zsh

# —— 分串、几个浏览器同时跑（2026-12-01 起分三路；2026-12-02 用户要求极致优化 CI，从写死的三路改成分串排队；2026-12-23 起还能分给几台机器）。
# 一串是必须连着跑的几个脚本：后面的用前面留下的页面、小工具、变量（不自己开页的、文件头写「接着」的）；串和串互不相干，各自从开页起。
# 几个浏览器（默认 3 个，HIMIND_WEB_LANES 改：GitHub 上由 工具/跑检查.py 给；想看得清楚些写 1）同时跑，谁跑完一串谁领下一串：先发长的、短的最后填空。
# 没过的接着跑别的串，全跑完只把没过的那几串再跑一回（原来整路从头重跑，要两到六分钟）。
# 每串在自己的子进程里跑，变量不串门，哪串偷用了别串的东西当场报出来；开跑前把窗口摆回 1280×800、清掉这个网址存下的
# （快捷键、纸、整页重开落回哪页），不靠前一串留下什么。
# 名单里谁先谁后不用管：长短照 seconds.txt 排（takeSeconds.py 照 GitHub 上的记录写，没量过的按 20 秒算）。
# 新加的脚本：自己开页、不用别的脚本的东西的单独成一串，接着别的的放进那一串。能不接就不接：最长的一串有多长，再多机器也快不过它。
# 一个脚本长了就在里面分段（怎么写见 lib/sections.zsh）：每一段自动成一串，名单里照旧只写脚本名。
# 几台机器一起跑（GitHub 上）：HIMIND_WEB_SHARE=3/14 只跑十四份里的第三份，怎么分见 lib/shares.zsh；截图对比要拿 main 比，单独一台，不分在里头。
# 看每份是哪些、约几秒：HIMIND_WEB_PLAN=14（只看不跑）。只跑其中几串（改了哪几个脚本时）：HIMIND_WEB_ONLY="partsFloat importOldTweets"，跑含这些脚本的那几串。
# 半路加开：HIMIND_WEB_MORE 写着一个文件，那个文件一出现（工具/跑检查.py 在别的几路都跑完、机器空出来时写），还有没人领的串，就加开浏览器到 HIMIND_WEB_MORE_LANES 个（默认 6）去领；已经在跑的串不动。
chains=("knowledgeSheet"
  "compareMain" "knowledgeWhole" "partsPage" "partsFloat" "partsFeedback" "noteClips" "projectHome" "githubTags" "projectRework" "categoryShelf" "projectStart"
  "projectEdit" "projectArchive" "imageViewer" "lostMedia" "videoDownload" "playerControls" "detailMenu exportImage" "exportVideo" "viewerFiles" "transcribe"
  "backup backupRemote backupSchedule backupDrill backupPassword restore" "shellPage" "settingsPage" "settingsWidths" "shortcuts" "notes" "knowledgeRename"
  "tasks" "knowledgeSave" "knowledgeSettings" "trash" "phone" "githubStars" "higithubImport" "projectIntros" "projectCover" "projectRedraw" "categorySets"
  "categories" "media" "settingsFirstLook importOldTweets mediaDownload backfill exportPlace" "readState" "localModels localQueue" "multiSelect" "noteMixed"
  "aiModels transcribeSettings" "searchPanel semanticSearch semanticMedia" "longList" "articles" "commandPalette" "authors" "comments" "listBrowse" "listRows"
  "copyPath" "searchAll" "listPage" "tweetDetail" "originalPage" "localTools" "chatgpt" "decisionModels" "imageModels" "sharing" "wordingPage" "appearance"
  "timeRail" "startList" "export" "mediaFiles" "translate" "unsorted" "firstRun" "articleText" "categoryIcons" "categoryNote" "biliVideo" "subcategories"
  "autoFiling" "reasons" "finds" "wechatLook" "wechatNote" "stats" "tidy" "pluginGuide" "inbox" "photoWall" "photoOpen" "wallGlide" "xhsVideo" "douyinVideo"
  "douyinPhotos" "youtubeVideo" "knowledge" "knowledgeFirst" "knowledgeTopic knowledgeEdit" "knowledgeMove" "knowledgeWalk" "knowledgeStates" "knowledgeKeys"
  "knowledgePaper" "knowledgeLibrary" "knowledgeUpdates" "knowledgeText" "knowledgeFind" "exportYouTube" "redditDetail" "projectRelated" "restoreArticle"
  "wechatVideoText" "translateAll" "noteRestore" "restoreDetail" "projectWall" "projectDetail" "biliEpisodes" "biliColumn" "biliForward" "livePhoto" "twoMacs"
  "infoBar" "imeKeys" "webOriginal" "originalMarks" "webDotSettings" "collectPage" "webShared" "webLive" "sourceGrid" "biliNote" "promptGather" "promptWall"
  "promptFilms" "promptTexts" "promptEdits" "promptSets" "promptChinese" "autoTranslate" "askBar" "knowledgeStudy" "assistantReport" "knowledgeOriginal"
  "knowledgeVerdict" "knowledgeSteps" "knowledgeUses" "knowledgeSources" "knowledgeIdeas" "knowledgeGrown" "knowledgeRows" "knowledgeUnder" "assistantEdits"
  "assistantKnowledge" "assistantCheck" "vectorModels" "assistantDeeds" "assistantWeb" "assistantKeep" "pictureWords"
)
browsers=${HIMIND_WEB_LANES:-3}
if [[ -z ${HIMIND_SCALE-} && -z ${HIMIND_WEB_QUEUE-} ]]; then
  # 这一个只管排队、收结果：每串的记录先写进临时文件夹，哪串先跑完先把它整段印出来，不和别的串的混在一起
  # 这个文件夹里的检查脚本都得在 chains 里：新加的忘了写进去，就一直不跑、也没人发现。
  # 不算的：入口自己、npm run check 的入口 check.sh、网页规模单跑的 listScale.sh、knowledgeScale.sh、tidyScale.sh
  listed=(${=chains})
  for f in $here/*.sh(N); do
    [[ ${f:t:r} == (browserCheck|check|listScale|knowledgeScale|tidyScale|shotsKey) ]] && continue
    (( ${listed[(Ie)${f:t:r}]} )) || { print -r -- "✗ ${f:t} 不在 browserCheck.sh 的 chains 里：新加的脚本要写进去（自己开页的单独一串，接着别的的放进那一串），不然一直不跑"; rm -rf -- $work; exit 1; }
  done
  split_sections "${chains[@]}" || { rm -rf -- $work; exit 1; }
  chains=("${split_chains[@]}")
  if [[ -n ${HIMIND_WEB_PLAN-} ]]; then print_shares $HIMIND_WEB_PLAN $here/seconds.txt "${(@)chains:#compareMain}"; rm -rf -- $work; exit 0; fi
  # 后台浏览器是什么样子：屏幕倍数、语言、一秒画几帧、画图用显卡还是软画（browserLook.js；云端检查第 02 张）
  # 分给几台机器时只在第一份里看：机器都一样，别的省下开这一回的两秒
  if [[ ${HIMIND_WEB_SHARE:-1/1} == 1/* && -z ${HIMIND_SHOTS_PART-} ]]; then
    look=$(AGENT_BROWSER_SESSION=$session-look agent-browser open about:blank >/dev/null 2>&1 \
      && AGENT_BROWSER_SESSION=$session-look agent-browser eval "$(cat $here/browserLook.js)" 2>/dev/null | tail -1)
    AGENT_BROWSER_SESSION=$session-look agent-browser close >/dev/null 2>&1 || true
    print -r -- "后台浏览器：${${look#\"}%\"}"
  fi
  picked=()
  only=(${=${HIMIND_WEB_ONLY-}})
  for chain in $chains; do
    if (( $#only == 0 )); then picked+=$chain; continue; fi
    # 点名一个脚本就是它的每一段；只要一段写 脚本名.第几段
    for member in ${=chain}; do (( ${only[(Ie)$member]} || ${only[(Ie)${member%.<->}]} )) && { picked+=$chain; break; }; done
  done
  (( $#picked )) || { print -r -- "✗ HIMIND_WEB_ONLY 写的脚本一串都对不上：$only"; rm -rf -- $work; exit 1; }
  # 分份、排长短：不分给几台机器时就是一份，长的在前
  [[ -z ${HIMIND_WEB_SHARE-} ]] || picked=("${(@)picked:#compareMain}")
  my_share ${HIMIND_WEB_SHARE:-1/1} $here/seconds.txt "${picked[@]}" || { rm -rf -- $work; exit 1; }
  picked=("${shared[@]}")
  [[ -z ${HIMIND_WEB_SHARE-} ]] || print -r -- "第 $HIMIND_WEB_SHARE 份：$#picked 串，照上回的用时合起来约 $shared_seconds 秒"
  (( $#picked )) || { print -r -- "✓ 网页这一份是空的：机器比串还多"; rm -rf -- $work; exit 0; }
  typeset -A web_pid
  added=0  # 半路加开过几个（最后那句印出来）
  # 起第 $2 个浏览器去领 $1 那一批的串
  start_browser() {
    local started
    HIMIND_WEB_SITE=$site HIMIND_WEB_PORT=$port HIMIND_WEB_QUEUE=$dir HIMIND_WEB_WORKER=$2 HIMIND_WEB_SHOTS=$work AGENT_BROWSER_SESSION=$session-$1-$2 \
      zsh $here/browserCheck.sh >$dir/浏览器$2.log 2>&1 &
    started=$!  # zsh 里直接写 web_pid[$2]=$! 存进去的是「$!」这两个字，要先过一道普通变量
    web_pid[$2]=$started
  }
  # 跑一批串（$1 是这一批叫什么，后面是串）：照先后放进队里，起几个浏览器去领；记下没过的那几串（failed_chains）和它们的记录（failed_logs）
  run_chains() {
    local batch=$1; shift
    local dir=$work/$batch n=$# i k f id code who secs alive members shown=() more=0 waiting
    mkdir -p $dir/排队 $dir/领走 $dir/结果 $dir/记录
    for i in {1..$n}; do print -r -- ${@[i]} >$dir/排队/$(printf %03d $i); done
    failed_chains=() failed_logs=()
    web_pid=()
    for k in {1..$(( n < browsers ? n : browsers ))}; do start_browser $batch $k; done
    while :; do
      # 别的几路跑完了（见上面「半路加开」）：还有没人领的串就加开，一批只加一回
      if (( ! more )) && [[ -n ${HIMIND_WEB_MORE-} && -e $HIMIND_WEB_MORE ]]; then
        more=1
        for (( k = ${#web_pid} + 1; k <= ${HIMIND_WEB_MORE_LANES:-6}; k++ )); do
          waiting=($dir/排队/*(N))
          (( $#waiting )) || break
          start_browser $batch $k
          if (( k - browsers > added )); then added=$(( k - browsers )); fi
        done
      fi
      alive=0
      for k in ${(k)web_pid}; do kill -0 ${web_pid[$k]} 2>/dev/null && alive=1; done
      for f in $dir/结果/*(N); do
        id=${f:t}
        (( ${shown[(Ie)$id]} )) && continue
        shown+=$id
        read code who secs <$f
        members=(${=$(<$dir/领走/$id)})
        print -r -- "━ 网页「${(j:、:)members}」（第 $who 个浏览器，$secs 秒）"
        cat $dir/记录/$id
        # 印了 ✗ 却没停下来的也算没过（tidy 量快慢那条后面接着印数字，把没过吞掉了，从 v0.4.405 到 v0.4.652 一直拦不住）
        if (( code == 0 )) && grep -q '^✗' $dir/记录/$id; then code=1; fi
        (( code == 0 )) || { failed_chains+="$members"; failed_logs+=$dir/记录/$id; }
      done
      (( alive )) || break
      sleep 0.2
    done
    for k in ${(k)web_pid}; do wait ${web_pid[$k]} 2>/dev/null || true; done
    web_pid=()
    # 领走了却没交结果（浏览器那个进程半路没了）、还排着没人领的，都算没过
    for f in $dir/领走/*(N) $dir/排队/*(N); do
      id=${f:t}
      (( ${shown[(Ie)$id]} )) && continue
      members=(${=$(<$f)})
      print -r -- "✗ 网页「${(j:、:)members}」没跑完：管它的浏览器半路没了，见 $dir/浏览器*.log"
      failed_chains+="$members"; failed_logs+=$dir/记录/$id
    done
  }
  serve
  run_chains 第一回 $picked
  # 没过的那几串单独再跑一回（2026-12-02 用户定，见 工具/跑检查.py「第一回没过的，单独再跑一回」）：同时跑时机器挤，掐时间的检查偶发没过。
  # 串里接着上一个的脚本用它留下的页面和小工具，拆不开，只能整串从头跑。再跑一回过了算过，印一行「⚠ 偶发：」（跑检查.sh 收起来在最后标出）；
  # 两回都没过才算没过。只想跑一回：HIMIND_WEB_NO_RETRY=1
  if (( $#failed_chains )); then
    touch $work/有没过的
    if [[ -z ${HIMIND_WEB_NO_RETRY-} ]]; then
      first=("${failed_chains[@]}") why=()
      for f in $failed_logs; do why+="${${$(grep -m1 '^✗' $f 2>/dev/null || true)#✗ }[1,100]}"; done
      print -r -- "━ 网页有 $#first 串第一回没过，单独从头再跑一回：${(j:；:)${(@)first// /、}}"
      run_chains 再跑 $first
      still=("${failed_chains[@]}")
      for i in {1..$#first}; do
        (( ${still[(Ie)${first[i]}]} )) && continue
        print -r -- "⚠ 偶发：网页「${first[i]// /、}」第一回没过（${why[i]:-没印出是哪条}），单独从头再跑一回过了"
      done
      failed_chains=("${still[@]}")
    fi
  fi
  (( $#failed_chains == 0 )) || { print -r -- "✗ 网页这几串没过：${(j:；:)${(@)failed_chains// /、}}（往上翻那一串的记录找 ✗）"; exit 1; }
  if (( added )); then
    print -r -- "✓ 网页 $#picked 串都过了（$browsers 个浏览器同时跑，别的几路跑完后又加开 $added 个）"
  else
    print -r -- "✓ 网页 $#picked 串都过了（$browsers 个浏览器同时跑）"
  fi
  exit 0
fi

serve

if [[ -n ${HIMIND_SCALE-} ]]; then
  source $here/listScale.sh; source $here/knowledgeScale.sh; source $here/tidyScale.sh
  exit 0
fi

# —— 一个浏览器：从队里领一串跑一串，没串可领就收工（排队、收结果的见上面）。
# 每个脚本跑完印一行用了几秒（⏱），CI 日志里看得出慢在哪、照它重排 chains。
# 一个脚本（一段）太长时，检查页上也报一句：最长的一串有多长，再多机器也快不过它
# （2026-12-23：一串 104 秒的合进了主线，网页那几份从一分钟变成两分钟，合的时候没人看见）
lap() {
  local took=$(( EPOCHREALTIME - lap_from ))
  printf '⏱ %s 用了 %.1f 秒\n' $1 $took
  if [[ -n ${GITHUB_ACTIONS-} && $1 != compareMain ]] && (( took > 35 )); then
    printf '::notice title=一串太长::网页 %s 一串就要 %.0f 秒，拖住整份：照 web/checks/lib/sections.zsh 切成几段\n' $1 $took
  fi
  lap_from=$EPOCHREALTIME
}
queue=$HIMIND_WEB_QUEUE
while :; do
  # 领一串：把它从「排队」挪进「领走」，挪得动的才归自己（同时去领的几个浏览器只有一个挪得动）
  web_chain_id=
  for f in $queue/排队/*(N); do mv $f $queue/领走/ 2>/dev/null && { web_chain_id=${f:t}; break; }; done
  [[ -n $web_chain_id ]] || break
  # 截图对比自己另开浏览器，这一个用不着
  if [[ $(<$queue/领走/$web_chain_id) != compareMain ]]; then
    ab set viewport 1280 800 >/dev/null 2>&1 || true
    ab eval "try { localStorage.clear(); sessionStorage.clear(); } catch {} true" >/dev/null 2>&1 || true
  fi
  web_chain_from=$EPOCHREALTIME
  # 脚本是 source 进来的，循环用的名字起得生僻，免得和脚本里的撞上
  (
    lap_from=$EPOCHREALTIME
    passed_at=$lap_from
    exec {aloud}>&1
    for web_lane_script in ${=$(<$queue/领走/$web_chain_id)}; do
      source_section $web_lane_script
      lap $web_lane_script
    done
  ) >$queue/记录/$web_chain_id 2>&1 &
  chain_pid=$!
  wait $chain_pid && web_chain_code=0 || web_chain_code=$?
  chain_pid=
  (( web_chain_code == 0 )) || failure_scene "$HIMIND_WEB_SHOTS/没通过-${queue:t}-$web_chain_id.png" >>$queue/记录/$web_chain_id 2>&1
  # 写好了再换上去：外面一看见结果就读，直接往里写会读到刚建好、还空着的那一下（2026-12-23 一份机器因此停过）
  printf '%d %s %.0f\n' $web_chain_code $HIMIND_WEB_WORKER $(( EPOCHREALTIME - web_chain_from )) >$queue/结果/.$web_chain_id
  mv $queue/结果/.$web_chain_id $queue/结果/$web_chain_id
done
