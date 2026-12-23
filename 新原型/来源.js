/* PROTOTYPE — 来源名单：收藏有哪些来源、在侧栏里的顺序、图标、各种叫法、怎么收进来，都只写在这一份里（侧栏、⌘K、搜索面板、搜索结果、知识库的「来源」都从这里读）。
   平台各占一个来源；视频、网页、文件三个不按平台分：视频是自己拖进来的视频文件，网页是插件收的普通网页（小众平台也算网页），文件是拖进来的 PDF、MD（docs/adr/0001）。
   侧栏只列收过内容的来源，顺序就是这份名单的顺序：英文名的平台在上，中文名的平台在下，最后是视频、网页、文件。加一个平台＝这里加一行，再选它的列表长什么样（look） */
(function () {
  const C = window.HMC;
  // n 名字 · id 编号 · ic 图标 · look 列表长什么样：推文 / 文章（左边列表、右边阅读页）/ 图文（瀑布流）/ 视频（封面网格）/ 文件
  // word 一条叫什么 · label 带上平台的叫法（知识库条目写「来源：」时用）
  // authors 作者表；authorTitle 侧栏里作者那一节的标题（不写就是没有作者，比如自己拖进来的视频和文件）；authorWord「全部作者」那一行怎么叫
  // tall 竖屏视频（封面竖着排）· local 是本机的文件（「在浏览器打开原文」换成「在访达中显示」）· how 怎么收进来（空页面上告诉你）· keys 打拼音首字母、英文也能找到它（⌘K、搜索面板）
  const SOURCES = [
    { n: 'X', id: 'tweet', ic: 'x', look: '推文', word: '推文', label: '推文', authors: C.authors, authorTitle: 'X 作者',
      how: '在 X（推特）上点推文旁边的保存按钮，推文会出现在这里。', keys: 'tt tuite twitter x' },
    { n: 'Reddit', id: 'reddit', ic: 'reddit', look: '文章', word: '帖子', label: 'Reddit 帖子', authors: C.redditUsers, authorTitle: 'Reddit 作者',
      how: '在 Reddit 帖子页点插件「保存一切」，帖子会存到这里，AI 会翻译整理成阅读页。', keys: 'rd reddit' },
    { n: 'Instagram', id: 'ins', ic: 'instagram', look: '图文', word: '帖子', label: 'Instagram 帖子', authors: C.insAuthors, authorTitle: 'Instagram 作者',
      how: '在 Instagram 上点 himind 的保存按钮，收藏的帖子会出现在这里。', keys: 'ins instagram ig' },
    { n: 'YouTube', id: 'youtube', ic: 'youtube', look: '视频', word: '视频', label: 'YouTube 视频', authors: C.ytAuthors, authorTitle: 'YouTube 作者',
      how: '在 YouTube 上点 himind 的保存按钮，收藏的视频会出现在这里。', keys: 'yt youtube' },
    // —— 上面是英文名的平台，下面是中文名的平台，最后是不按平台分的三个
    { n: '公众号', id: 'wechat', ic: 'wechat', look: '文章', word: '文章', label: '公众号文章', authors: C.wechatAccounts, authorTitle: '公众号作者', authorWord: '公众号',
      how: '在公众号文章页点插件「保存一切」，文章会出现在这里，AI 会按你的规范生成阅读页。', keys: 'gzh gongzhonghao wechat' },
    { n: '小红书', id: 'xhs', ic: 'redbook', look: '图文', word: '笔记', label: '小红书笔记', authors: C.xhsAuthors, authorTitle: '小红书作者',
      how: '在小红书上点 himind 的保存按钮，收藏的笔记会出现在这里。', keys: 'xhs xiaohongshu' },
    { n: '抖音', id: 'douyin', ic: 'douyin', look: '视频', tall: true, word: '视频', label: '抖音视频', authors: C.douyinAuthors, authorTitle: '抖音作者',   // tall：竖屏视频
      how: '在抖音网页版点 himind 的保存按钮，收藏的视频会出现在这里。', keys: 'dy douyin tiktok' },
    { n: '哔哩哔哩', id: 'bili', ic: 'bilibili', look: '视频', word: '视频', label: '哔哩哔哩视频', authors: C.biliAuthors, authorTitle: '哔哩哔哩作者',
      how: '在哔哩哔哩点 himind 的保存按钮，收藏的视频会出现在这里。', keys: 'bl blbl bilibili b站' },
    { n: '视频', id: 'video', ic: 'video', look: '视频', word: '视频', label: '视频', local: true,
      how: '把视频文件拖进窗口任何地方，就收进这里。', keys: 'sp shipin video' },
    { n: '网页', id: 'web', ic: 'globe', look: '文章', word: '网页', label: '网页', authorTitle: '网站', authorWord: '网站',
      how: '在任意网页上点插件「保存一切」，正文会存到这里；不在上面这些平台里的小众网站也收在这里。', keys: 'wy wangye web' },
    { n: '文件', id: 'file', ic: 'doc', look: '文件', word: '文件', label: '文件', local: true,
      how: '把 PDF、MD 拖进窗口任何地方，就收进这里。', keys: 'wj wenjian file pdf md' },
  ];
  SOURCES.forEach(s => { s.authorWord = s.authorWord || '作者'; });

  // 演示用：地址后面加 ?没收过=Instagram,文件，就当这几个来源还没收过东西（侧栏里没有它们，收进第一条时才出现）
  const none = (new URLSearchParams(location.search).get('没收过') || '').split(/[,，]/).map(n => (SOURCES.find(s => s.n === n) || {}).id).filter(Boolean);
  if (none.length) C.items = C.items.filter(it => !none.includes(it.source));

  window.SOURCES = SOURCES;
})();
