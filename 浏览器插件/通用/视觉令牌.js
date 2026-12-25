(() => {
  "use strict";

  // 插件的按钮、悬停说明和提示条长在别人的网页上，要像那个网站自己的东西，
  // 所以不用 himind 的 DESIGN.md，而是这里这一份；数值来自 2026-10 在真推特上量的结果，排在一行字里的那三个照 2026-12 微信的样式表定。
  // 以后加别的平台，若该平台长相差很多，再按平台分组。
  const tokens = Object.freeze({
    font: "TwitterChirp, -apple-system, BlinkMacSystemFont, \"PingFang SC\", \"Segoe UI\", Roboto, Helvetica, Arial, sans-serif", // 同推特正文字体。
    overlayDepth: "2147483647", // 浮层必须盖过网页自己的所有层；这是层级不是尺寸。

    // 保存按钮：推特操作栏图标是 18.75px（详情页主推文 22.5px），悬停圆底比图标大 16px。
    buttonIcon: "20px", // 旧油猴按钮的尺寸，用户已看惯。
    buttonIconLarge: "24px", // 详情页主推文的大操作栏，按 20 / 18.75 同比放大。
    buttonBox: "34px", // 推特悬停圆底 34.75px。
    buttonBoxLarge: "38px", // 推特大操作栏悬停圆底 38.5px。
    buttonGap: "1px", // 和左边分享图标隔 12px（推特图标间距）＝ 操作栏自带的 4px 空隙 ＋ 这 1px ＋ 按钮内留白 7px。
    buttonOverhang: "-7px", // 图标右边缘对齐操作栏右边缘，悬停圆底像推特一样探出去。
    // 新版推特（2026-12 起，x-web）那一排：每个图标占一个方格，格子挨着不留空，最后一格的右边就是那一排的右边
    // （那一排两头各比正文宽出 8px）。按钮跟在分享后面也占一格，和推特自己的图标一样隔一格；图标照旧比推特的大一点。
    cellBox: "36px", // 普通那一排的方格（推特图标 18.75px），量自 2026-12 的真推特。
    cellBoxLarge: "40px", // 详情页主推文那一排的方格（推特图标 20px）。
    cellIconLarge: "21.33px", // 20 × 20 / 18.75：和普通那一排一样比推特的图标大这个比例。
    buttonHoverBackground: "rgba(29, 155, 240, .1)", // 推特图标悬停时的淡蓝圆底。
    buttonFocus: "#1D9BF0", // 推特蓝，键盘选中时的描边。
    hoverDuration: "200ms", // 推特悬停变色用时。
    badgeDefault: "#0F1419", // 推特黑：黑圆白箭头，旧油猴按钮的样子。
    badgeSaved: "#1D9BF0", // 推特蓝：蓝圆白勾。
    badgeFailed: "#FF2D55", // 旧油猴按钮的红色感叹号。
    badgeMark: "#FFFFFF", // 圆里的箭头、勾、感叹号。
    spinnerTrack: "rgba(83, 100, 113, .25)", // 推特图标灰的淡色，转圈底环。
    spinnerArc: "#536471", // 推特图标灰，转圈的弧。
    spinnerDuration: "800ms", // 旧油猴按钮转一圈的时间。

    // 排在一行字里（保存按钮的 inline 摆法）：公众号文章页标题下面那一行（原创 · 署名 · 公众号名 · 时间）的最后一项
    // （2026-12-05 用户在小样里定），照微信自己这一行每一项的排法摆（2026-12 微信的样式表：每项右边空 10px、新版 12px，
    // 下边空 10px；行高 20px、新版 21.75px）。圆底比图标四周各大 7px（(buttonBox − buttonIcon) ÷ 2），下面三个数都是把这 7px 收回来：
    inlineButtonLead: "-7px", // 左边：图标离前一项的字，正好是微信前一项自己右边的空，和别的各项之间一样宽。
    inlineButtonRise: "-7px", // 上边：圆底往上探出去，不把这一行撑高。
    inlineButtonFoot: "3px", // 下边：微信每项下边空 10px，减去圆底往下探出的 7px；这样图标的中线和字的中线在一条线上。
    // 短文、小绿书正文后面时间那一行（「上海 13小时前 已修改」，2026-12-15 用户在小样里选的；量的是用户给的两篇真页面）：
    // 每项右边空 8px、下边只空 4px，行高 20px。左边照上面那个数（图标离前一项的字正好 8px），上下另定：
    inlineShareRise: "-8px", // 上边：圆底往上探出去 8px。字的中线比 20px 行高的正中高半像素，多探 1px 图标跟着抬高半像素，和字的中线对齐。
    inlineShareFoot: "-3px", // 下边：每项下边空 4px，减去圆底往下探出的 7px；按钮占 23px 高，不超过每项的 24px，这一行不变高。

    // 小红书笔记右栏底下那一排（点赞、收藏、评论、分享，小红书这条线第 02 张；2026-12-16 用户在小样里定、在真页面上量的）：
    // 用大的那一档（图标 24px，和小红书那排图标一样大），左右照上面 buttonGap、buttonOverhang（图标离分享图标 16px：分享那格右边自带 8px，
    // 再加 1px 和按钮内留白 7px，和小红书那排图标之间一样；图标右边缘对齐那一排的右边）。这一排只有图标高（24px）：
    tightRowRise: "-7px", // 上下：圆底各往外探 7px，不把这一排撑高。

    // 抖音（抖音这条线第 01 张，2026-12-16 用户在小样里选了 A「分享下面，图标下写「保存」」；数照小样在真页面上摆的）：
    // 抖音是黑底，按钮换成白圆黑箭头（存好了照旧蓝圆白勾、没存上红圆感叹号），和抖音自己的每一项一样带一行字「保存」。
    darkBadgeDefault: "#FFFFFF", // 白圆。
    darkBadgeMark: "#161823", // 抖音的底色，白圆里的箭头。
    darkSpinnerTrack: "rgba(255, 255, 255, .25)", // 黑底上的转圈底环。
    darkSpinnerArc: "#FFFFFF",
    captionText: "#FFFFFF", // 「保存」两个字，和抖音那几项的数一样白。
    captionFont: "15px/23px \"PingFang SC\", DFPKingGothicGB-Medium, sans-serif", // 量的是抖音那几项下面的数。
    captionHoverOpacity: ".8", // 悬停时整项淡一点（黑底上不画圆底）。
    // 视频右边那一列（精选、搜索、作者主页点开的那一层）：放在分享下面，一项 53px 宽，图标在上、字在下
    columnWidth: "53px", // 抖音那一列每项的宽。
    columnTop: "16px", // 图标上面空的，和分享那一项的数隔开，跟那一列每项之间一样。
    columnIcon: "32px",
    columnCaptionGap: "10px", // 图标和字之间。
    // 窗口矮时抖音把那一列换成小一号的（2026-12-17 在真页面上量的：窗口 556 高时每项 59 高，图标 24.8px、离这一项顶上 5.6px，
    // 数字 12px/23px、离图标 5.6px；640 高起照旧：每项 74 高，图标 35px、离顶 11px，数字 15px、离图标 5px）。插件照那一列数字的字号认
    // （比 columnCaptionSize 小就是小一号的），按钮换成下面这几个数：正常时按钮比抖音多空的那 5px 照图标大小的比例（24.8 ÷ 35）换算。
    // 宽的窗口抖音把整列放大，按钮在那一列里跟着一起放大，不用另管
    columnCaptionSize: 15, // 抖音那一列正常时数字的字号（px）
    columnCompactTop: "9px", // 5.6 + 5 × 24.8 ÷ 35
    columnCompactIcon: "23px", // 32 × 24.8 ÷ 35
    columnCompactGap: "9px", // 5.6 + (10 − 5) × 24.8 ÷ 35
    columnCompactCaption: "12px", // 和抖音小一号那一列的数字一样大，行高照旧 23px
    // 直接打开的视频页：视频下面那一行（点赞、评论、收藏、分享）的最后，图标在左、字在右
    rowHeight: "46px", // 那一行每项的高。
    rowLead: "3px", // 离分享那一项的数。
    rowBox: "42px", // 图标那一格，和抖音那一行的图标格一样宽。
    rowIcon: "28px",
    rowCaptionWeight: "500", // 那一行的数是半粗。

    // YouTube（YouTube这条线第 02 张，2026-12-17 用户在小样里选的：视频页「分享」后面和 YouTube 那几颗一样的灰圆钮、不写字；
    // Shorts 右边那一列「分享」下面的灰圆钮、下面写「himind」）。圆多大、底色、字的样子平台照旁边「分享」那一项现量
    // （YouTube 跟着窗口大小、深浅色换，平台/YouTube/视频保存界面.js），量不到时用下面这几个（2026-12-17 在真页面上量的浅色）：
    tonalBox: "40px", // 视频页那一排的圆钮；Shorts 那一列是 48px，现量。
    tonalFill: "rgba(0, 0, 0, .05)", // 浅色时的底，和 YouTube 那几颗一样。
    tonalFillHover: "rgba(0, 0, 0, .1)", // 浅色时指上去。
    tonalFillHoverDark: "rgba(255, 255, 255, .2)", // 深色时指上去（深色的底现量，是白的 10%）。
    tonalIcon: "24px", // 和 YouTube 那几颗的图标一样大。
    tonalLead: "8px", // 视频页：离分享那一颗，和那一排每颗之间一样。
    tonalCaptionGap: "4px", // Shorts：字离圆钮。
    tonalCaptionFont: "12px/18px Roboto, Arial, sans-serif", // Shorts 那一列每项下面的字。
    tonalCaptionText: "#0F0F0F", // YouTube 浅色时的字。

    // Reddit（Reddit这条线第 01 张，2026-12-17 用户在小样里选的：帖子下面那一排「Share」后面，himind 自己的圆钮、不带底色不写字）：
    // 那一排每颗胶囊 32 高、每颗隔 12（那一排自己的间距，2026-12-17 在真页面上量的）；圆钮和胶囊一样高，图标照旧 buttonIcon，指上去淡蓝圆底。
    roundBox: "32px",

    // 哔哩哔哩视频页（哔哩哔哩这条线第 03 张，2026-12-23 用户在小样里选的 A：「分享」后面，圆箭头带「保存」，和那四个一样大）。
    // 格子多宽、图标格多大、字的样子平台照旁边现量（平台/哔哩哔哩/视频保存界面.js，跟着窗口大小变），量不到用下面这几个
    // （2026-12-23 在 1440 宽的真页面上量的）。字色、蓝色用网页自己的变量，跟着它的深浅色走。
    lineWidth: "92px", // 每一格的宽。
    lineHeight: "28px",
    lineIcon: "28px", // 图标那一格；圆画 23px，和投币一样大。
    lineIconGap: "8px", // 图标到字。
    lineFont: "500 13px/28px -apple-system, BlinkMacSystemFont, \"PingFang SC\", sans-serif",
    lineText: "var(--text2, #61666D)",
    lineActive: "var(--brand_blue, #00AEEC)", // 指上去、存好了：图标和字都是哔哩哔哩的蓝。
    lineSpinnerTrack: "rgba(97, 102, 109, .22)",
    lineSpinnerArc: "#61666D",
    // 哔哩哔哩的封面（第 04 张，同一天在小样里选的白圆）：左上角，和右上角那颗 28 的「稍后再看」离边一样远、圆心一样高；
    // 层级比它的 9 高一层，自动预览放起来也盖不住。封面深浅都有，所以不管网页深浅色都是白底，靠阴影从亮的封面上显出来。
    coverBox: "28px", // 点的地方；圆画 23px。
    coverInset: "8px",
    coverDepth: "10",
    coverFill: "#FFFFFF",
    coverFillHover: "#ECEEF0",
    coverMark: "#161823",
    coverShadow: "0 1px 3px rgba(0, 0, 0, .35)",
    coverSpinnerTrack: "rgba(22, 24, 35, .16)",
    // 哔哩哔哩的动态、专栏页（第 05 张，同一天在小样里选的「单独一张小卡片」）：右边那一列下面一张小方卡，底、圆角、离边、图标和字
    // 都和那一列里的一格一样（2026-12-24 在 opus、t.bilibili.com 两种真页面上量的，一样大）。
    cardBox: "58px",
    cardInset: "8px", // 图标离卡片上边。
    cardGap: "12px", // 离那一列，也是正文到那一列的距离。
    cardRoom: 82, // 下面要空出这么多（12＋58＋12）才放得下，不碰底下那几颗（px，算位置用）。
    cardRadius: "6px",
    cardFill: "var(--bg1, #FFFFFF)",
    cardIcon: "24px", // 线条图标，圆的外圈 20，和投币一样粗细。
    cardCaptionGap: "4px",
    cardTextSize: "12px", // 字体跟着那一列。
    cardTextLine: "14px",
    cardCaption: "var(--text3, #9499A0)", // 平时字比图标浅一点，和那一列一样。
    // 哔哩哔哩动态列表每一条底下「转发、评论、点赞」那一排（第 12 张）：按钮是第四格，和那三格一样大、一样的图标和字
    // （2026-12-24 在动态首页、UP 主空间两种真页面上量的，一样大）。字体跟着那一排。
    footWidth: "104px",
    footHeight: "50px",
    footIcon: "18px", // 线条图标，圆的外圈 15，和评论那个气泡一样大。
    footIconGap: "4px",
    footTextSize: "13px",

    // Instagram（Instagram这条线第 05 张，2026-12-24 用户在小样里选的 A「收藏旁边」和格子上「放」；2026-12-24 在登录以后的首页、点开的帖子、
    // 整屏短视频三种真页面上量的）：和赞、评论、书签那几颗一样，24 的线条图标、线粗 2，不带底色不写字；颜色现量书签的，深色时跟着换。
    insIconSize: 24, // px，算位置也用。
    insReach: "-8px", // 能点的地方四周各大 8px，和它自己那几颗的 40 一样。
    insGap: 16, // 离书签（px，算位置用）：点开的帖子里那几颗图标之间就是 16。
    insColumnGap: 20, // 整屏短视频右边那一列，每一项之间（px，算位置用）。
    insInk: "#0C1014", // 量不到书签的颜色时用。
    insInkSoft: "#6A717A", // 指上去变灰。
    insInkSoftDark: "#A0A7B0",
    insTrack: ".18", // 转圈的底环：图标颜色的淡色。
    insSaved: "#0095F6", // Instagram 的蓝。
    insFailed: "#FF3040", // Instagram 的红，赞过的心就是它。
    insPop: ".32s cubic-bezier(.2, 1.4, .4, 1)", // 存好、没存上那一下弹出来。

    // 悬停说明：照推特自己的黑色小胶囊。
    tipBackground: "rgba(0, 0, 0, .8)",
    tipText: "#FFFFFF",
    tipSize: "11px",
    tipLine: "12px",
    tipPadding: "4px 8px",
    tipRadius: "16px",
    tipMaxWidth: "240px",
    tipGap: 1, // 说明顶边离按钮圆底的距离（px，算位置用）。
    tipMargin: 8, // 说明离窗口边缘至少留的距离（px，算位置用）。
    tipDelay: 600, // 鼠标停多久出现（ms），同推特。

    // 提示条：一次只显示最新一条，深色，放在窗口底部正中，不挡推特右下角的 Grok 和私信按钮。
    toastBackground: "rgba(15, 20, 25, .95)",
    toastText: "#FFFFFF",
    toastSize: "14px",
    toastLine: "20px",
    toastPadding: "10px 16px",
    toastRadius: "8px",
    toastShadow: "0 4px 16px rgba(0, 0, 0, .2)",
    toastBottom: "32px",
    toastMaxWidth: "min(480px, calc(100vw - 32px))",
    toastLeaveDuration: 300, // 淡出用时（ms）。
    toastSuccessLifetime: 3500, // 用户沿用旧脚本习惯：保存或重新抓取成功显示 3.5 秒。
    // 普通网页右下角那颗小圆钮（网页这条线第 02 张，用户在小样里选的 A）：不管网页深色浅色都是白圆，靠一圈细边和阴影从网页上显出来。
    dotBox: "40px",
    dotIcon: "24px",
    dotRight: "20px",
    dotBottom: "132px", // 让开右下角最常见的客服、回到顶部那几颗。
    dotGap: 12, // 离网站自己角上的按钮、离窗口上下边至少这么远（px，算位置用）。
    dotFill: "#FFFFFF",
    dotShadow: "0 0 0 .5px rgba(15, 20, 25, .14), 0 2px 10px rgba(15, 20, 25, .12)",
    dotShadowHover: "0 0 0 .5px rgba(15, 20, 25, .2), 0 4px 16px rgba(15, 20, 25, .2)",
    dotPress: ".96",
    dotDuration: ".22s cubic-bezier(.2, .8, .2, 1)",
    // 右键小圆钮出来的小菜单（网页这条线第 04 张）：和小圆钮一样不管网页深浅都是白底。
    menuPadding: "4px",
    menuRadius: "10px",
    menuItemRadius: "6px",
    menuItemHeight: "28px",
    menuItemPadding: "10px",
    menuMaxWidth: "min(360px, calc(100vw - 96px))",
    menuFont: "13px -apple-system, BlinkMacSystemFont, sans-serif",
    menuText: "#0F1419",
    menuHover: "rgba(15, 20, 25, .06)",
    menuShadow: "0 0 0 .5px rgba(15, 20, 25, .14), 0 8px 28px rgba(15, 20, 25, .18)",
    menuGap: 8, // 菜单离小圆钮（px，算位置用）。
    toastAlreadyLifetime: 4000, // 已存过的提示显示 4 秒。
    toastNotLoadedLifetime: 4000, // 内容没抓到、长文要点开的提示显示 4 秒。
    toastFailureLifetime: 8000, // 失败、没连上的提示显示 8 秒，便于看清下一步。
    toastActionLifetime: 8000, // 带按钮的提示（自动保存存好了带「在 himind 里看」）至少显示 8 秒，来得及把鼠标挪过去。
    // 提示里的按钮（「打开 himind」）：推特蓝粗体，在深底上对比度约 6:1；悬停、键盘选中照保存按钮的样子。
    toastActionText: "#1D9BF0",
    toastActionWeight: "700",
    toastActionHoverBackground: "rgba(29, 155, 240, .16)", // 深底上比保存按钮的 .1 略浓一点才看得出。
    toastActionFocus: "2px solid #1D9BF0",
    toastActionFocusOffset: "-2px", // 描边画在按钮里面，不压到提示条的边。
    toastActionPadding: "6px 8px", // 点的地方约 32px 高。
    toastActionMargin: "-6px -8px -6px 4px", // 往外撑开，不把提示条撑高；和前面的话隔 4＋8＝12px（推特图标的间距）。
    // 两个按钮挨着（「在 himind 里看」「撤销」）时后一个往右让：悬停的底色之间隔 4px（不叠在一起），两个字隔 12＋8＝20px。
    toastActionBetween: "12px",
    toastActionRadius: "4px",
  });

  globalThis.HimindVisualTokens = tokens;
})();
