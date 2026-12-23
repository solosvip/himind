/* PROTOTYPE — 收藏的样例数据（全部是编的），刷新复原 */
(function () {
  const img = (label, hue, w = 1200, h = 750, dark = false) => {
    const a = `hsl(${hue},${dark ? 28 : 68}%,${dark ? 20 : 86}%)`, b = `hsl(${(hue + 36) % 360},${dark ? 32 : 72}%,${dark ? 30 : 74}%)`;   // 样式例外：样例数据里画假图片用的颜色，不是界面样式
    const fg = dark ? '#eceef2' : '#1f2328';   // 样式例外：样例数据里画假图片用的颜色，不是界面样式
    const svg = `<svg xmlns='http://www.w3.org/2000/svg' width='${w}' height='${h}' viewBox='0 0 ${w} ${h}'><defs><linearGradient id='g' x1='0' y1='0' x2='1' y2='1'><stop offset='0' stop-color='${a}'/><stop offset='1' stop-color='${b}'/></linearGradient></defs><rect width='100%' height='100%' fill='url(#g)'/><rect x='${w * .08}' y='${h * .12}' width='${w * .55}' height='${h * .07}' rx='${h * .02}' fill='${fg}' opacity='.12'/><rect x='${w * .08}' y='${h * .24}' width='${w * .8}' height='${h * .04}' rx='${h * .015}' fill='${fg}' opacity='.08'/><rect x='${w * .08}' y='${h * .31}' width='${w * .7}' height='${h * .04}' rx='${h * .015}' fill='${fg}' opacity='.08'/><text x='50%' y='74%' text-anchor='middle' font-family='-apple-system,PingFang SC,sans-serif' font-size='${Math.round(Math.min(w, h) / 20)}' fill='${fg}' opacity='.72'>${label}</text></svg>`;
    return { label, src: 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(svg), w, h };
  };

  const pic = (id, label, w = 1200, h = 800) => ({ label, src: `https://picsum.photos/id/${id}/${w}/${h}`, w, h });
  const tall = (id, label) => pic(id, label, 900, 1200);

  const authors = {
    amu_tools: { name: '工具箱阿木', handle: 'amu_tools', pic: 26, py: 'gjxam', bio: '每天分享一个能直接用的免费工具', banner: 74, pinned: true },
    promptlab: { name: 'Prompt 研究所', handle: 'promptlab', pic: 1069, py: 'pyjs', bio: '生图提示词，拿去就能用', banner: 64, pinned: true },
    xiaolan_dev: { name: '独立开发者小蓝', handle: 'xiaolan_dev', pic: 832, py: 'dlkfzxl', bio: '一人公司第二年，记录过程', banner: 10 },
    nomad_k: { name: '数字游民老K', handle: 'nomad_k', pic: 883, py: 'szymlk', bio: '边旅行边写代码', banner: 13 },
    design_meow: { name: '设计喵', handle: 'design_meow', pic: 40, py: 'sjm', bio: 'AI 设计工作流', banner: 82 },
    leo_eff: { name: '效率控 Leo', handle: 'leo_eff', pic: 473, py: 'xlkl', bio: '把重复的事交给 AI', banner: 46 },
    ai_watcher: { name: 'AI 观察员', handle: 'ai_watcher', pic: 1024, py: 'aigcy', bio: '新模型第一时间实测', banner: 43 },
    skill_shop: { name: 'Skill 工坊', handle: 'skill_shop', pic: 491, py: 'sgf', bio: '分享好用的 Claude / Codex 技能', banner: 29 },
    pm_notes: { name: '产品笔记', handle: 'pm_notes', pic: 24, py: 'cpbj', bio: '产品经理的 AI 笔记', banner: 66 },
    zhou_codes: { name: '码农小周', handle: 'zhou_codes', pic: 1012, py: 'mnxz', bio: '写给非程序员的技术解读', banner: 84 },
    amy_growth: { name: '增长 Amy', handle: 'amy_growth', pic: 1027, py: 'zza', bio: '内容增长实验', banner: 110 },
    echo_pod: { name: '播客 Echo', handle: 'echo_pod', pic: 836, py: 'bke', bio: '播客主理人，聊 AI 与生活', banner: 53 },
  };

  const categories = [
    { id: 'c-prompt', name: '生图提示词' }, { id: 'c-skill', name: 'Skill' }, { id: 'c-solo', name: '一人公司' },
    { id: 'c-tool', name: 'AI 工具' }, { id: 'c-write', name: '写作方法' },
  ];

  const T = (id, a, saved, text, o = {}) => ({ id, source: 'tweet', author: a, saved, published: o.pub || saved, text,
    images: o.images || [], stats: o.stats || { reply: 12 + id.length * 7, repost: 40 + id.length * 31, like: 300 + id.length * 210, view: (2 + id.length) + '.1万' },
    cats: o.cats || [], status: o.status || '未读', thread: o.thread || [], replies: o.replies || [], kb: o.kb || null, quote: o.quote || null, proc: o.proc || 'done' });
  const R = (id, a, self, text, time, like) => ({ id, author: a, self, text, time, like });

  const tweets = [
    T('t01', 'amu_tools', '2026-10-18 09:42', '发现一个宝藏：会议录音直接拖进去，3 分钟出纪要和待办清单，全程在本地跑，不上传任何东西。\n\n我拿一小时的周会录音试了，人名、数字都没错。步骤在下面 👇',
      { images: [pic(1, '拖入录音生成纪要'), pic(3, '生成的待办清单')], cats: ['c-tool'], stats: { reply: 128, repost: 860, like: 5400, view: '41万' },
        thread: [{ text: '1/ 第一次打开要下一个 300MB 的语音模型，之后就不用联网了。' }, { text: '2/ 支持 mp3、m4a、wav，最长试过 3 小时，16G 内存的 Mac 很稳。', images: [pic(5, '设置页：选择语音模型')] }],
        replies: [R('r1', 'amu_tools', true, '补充：Windows 版下周出，已经在测了。', '2小时前', 210), R('r2', 'amu_tools', true, '有人问方言，粤语和四川话效果还行，闽南语不太行。', '1小时前', 96),
          R('r3', 'leo_eff', false, '收藏了，正好每周都要写纪要', '2小时前', 12), R('r4', 'pm_notes', false, '和飞书妙记比怎么样？', '1小时前', 8), R('r5', 'echo_pod', false, '播客转文字也能用吗', '58分钟前', 3), R('r6', 'nomad_k', false, '求链接', '40分钟前', 1)] }),
    T('t02', 'promptlab', '2026-10-18 08:15', 'Golden hour street editorial — a woman in an oversized beige suit walking toward the camera, warm backlight, 35mm film grain, shallow depth of field.\n\n中文：黄昏街拍时尚大片，米色宽松西装迎面走来，暖色逆光，胶片颗粒感，浅景深。',
      { images: [tall(64, '效果图 1'), tall(22, '效果图 2'), tall(91, '效果图 3')], cats: ['c-prompt'], status: '标星', stats: { reply: 44, repost: 320, like: 2100, view: '12万' },
        replies: [R('r1', 'promptlab', true, '把 beige 换成 burgundy 就是酒红色版本。', '3小时前', 88)] }),
    T('t03', 'skill_shop', '2026-10-18 07:50', '分享一个我每天都在用的 Skill：「周报生成器」。\n\n把这周的聊天记录、提交记录丢给它，自动按「完成了什么 / 卡在哪 / 下周做什么」三段写好，语气还能选正式或轻松。',
      { cats: ['c-skill'], images: [pic(7, 'Skill 目录结构')], stats: { reply: 66, repost: 540, like: 3900, view: '22万' }, proc: 'running' }),
    T('t04', 'ai_watcher', '2026-10-17 23:05', '新模型的长记忆功能实测了一晚上，结论先放这：\n\n✅ 适合跟 AI 合作好几周的项目，它记得你前面定的设定\n⚠️ 一定去设置里看一眼它都记住了什么，不想留的删掉',
      { stats: { reply: 210, repost: 1300, like: 8800, view: '96万' }, replies: [R('r1', 'ai_watcher', true, '补一张设置页截图，红框那里可以逐条删记忆。', '6小时前', 450)] }),
    T('t05', 'xiaolan_dev', '2026-10-17 22:10', '一人公司满一年，月收入从 0 到 3 万。复盘三件最关键的事：\n\n1. 先找到愿意付钱的 10 个人，再写代码\n2. 定价别怕高，便宜招来的往往最难伺候\n3. 每周固定写一篇过程记录，80% 的客户从这里来',
      { images: [pic(60, '一年收入曲线')], cats: ['c-solo'], status: '已进知识库', kb: 'k01', stats: { reply: 302, repost: 1900, like: 12000, view: '88万' },
        replies: [R('r1', 'xiaolan_dev', true, '很多人问工具栈，单独写了一条，在主页置顶。', '1天前', 340), R('r2', 'amy_growth', false, '第三点太真实了', '1天前', 56)] }),
    T('t06', 'design_meow', '2026-10-17 21:30', '用 AI 做品牌 logo 的完整流程，从想名字到出图到矢量化，一共 5 步，全部免费工具。', { images: [pic(20, '第 1 步：起名'), pic(26, '第 2 步：草图'), pic(39, '第 3 步：出图'), pic(104, '第 4 步：矢量化')], cats: ['c-prompt', 'c-tool'] }),
    T('t07', 'leo_eff', '2026-10-17 20:12', '把邮箱里每天几十封通知邮件交给 AI 分拣后，我每天少看 40 分钟邮箱。规则只有三条，贴在下面。', { cats: ['c-tool'] }),
    T('t08', 'promptlab', '2026-10-17 18:40', '工笔画风格的古装仙女，站在扫地机器人上腾云驾雾 ☁️ 提示词：\n\nGongbi painting style, an ancient Chinese fairy standing on a robot vacuum, flowing ribbons, misty clouds, delicate lines, mineral pigments',
      { images: [tall(82, '工笔仙女')], cats: ['c-prompt'], stats: { reply: 90, repost: 1100, like: 9300, view: '60万' } }),
    T('t09', 'zhou_codes', '2026-10-17 16:22', '给非程序员讲清楚「向量搜索」：\n\n普通搜索找的是「字一样」，向量搜索找的是「意思像」。你搜「便宜的办公软件」，它能找到写着「免费替代 Office」的文章。', { cats: [] }),
    T('t10', 'skill_shop', '2026-10-17 14:05', '这个 Skill 能把任意网页一键变成公众号排版，图片自动转存，标题还能生成 5 个备选。', { cats: ['c-skill', 'c-write'], images: [pic(24, '排版前后对比')] }),
    T('t11', 'nomad_k', '2026-10-17 11:48', '在清迈住了三个月，每月生活费 6000 块，网速比我北京家里还快。数字游民城市清单更新了一版。', { images: [pic(42, '清迈共享办公'), pic(13, '清迈的海')], proc: 'failed' }),
    T('t12', 'amy_growth', '2026-10-17 09:30', '新号没粉丝也能被推荐的 4 个入口，我上个月用新号测了，第一篇就 3 万阅读：', { cats: ['c-write'], status: '已读' }),
    T('t13', 'pm_notes', '2026-10-16 22:40', '产品经理用 AI 写需求文档，最容易踩的坑是「让它直接写」。正确姿势是先让它反问你 10 个问题。', { cats: ['c-write'] }),
    T('t14', 'amu_tools', '2026-10-16 20:18', '免费替代付费抠图软件的 3 个网站，头发丝和玻璃杯都试了：', { images: [pic(21, '抠图对比：高跟鞋'), pic(40, '抠图对比：猫')], cats: ['c-tool'], status: '已读' }),
    T('t15', 'echo_pod', '2026-10-16 18:00', '播客剪辑我现在全交给 AI：自动去口癖、去长停顿、生成章节和 shownotes。一期 1 小时的节目从 3 小时缩到 20 分钟。', { cats: ['c-tool'] }),
    T('t16', 'xiaolan_dev', '2026-10-16 15:12', '一人公司的工具栈（置顶）：记账、客服、发票、官网、邮件营销，每个都标了免费额度。', { cats: ['c-solo', 'c-tool'], images: [pic(9, '工具栈一览')] }),
    T('t17', 'design_meow', '2026-10-16 10:44', '同一个提示词，换 4 个不同的风格词，出来的图差别有多大：', { images: [pic(111, '复古胶片'), pic(35, '微距'), pic(117, '舞台光'), pic(25, '水彩感')], cats: ['c-prompt'] }),
    T('t18', 'ai_watcher', '2026-10-15 21:20', '某平台下月起免费用户每日额度从 50 次调到 30 次，付费不受影响。现在还在免费用的，建议先把常用提示词备份。', { status: '不要了' }),
    T('t19', 'skill_shop', '2026-10-15 17:35', 'Skill 写得好不好，看三点：\n1. 触发词是不是你平时会说的话\n2. 每一步有没有写清楚「做完的标准」\n3. 失败了它知不知道停下来问你', { cats: ['c-skill'], status: '标星' }),
    T('t20', 'leo_eff', '2026-10-15 09:10', '用 AI 规划家庭旅行的提问模板，先给预算、天数、同行人，再让它输出表格。', { cats: ['c-write'] }),
    T('t21', 'zhou_codes', '2026-10-14 22:50', '为什么本地模型越来越香：隐私、免费、断网也能用。代价是第一次要下载几个 G，电脑内存最好 16G 起。', {}),
    T('t22', 'promptlab', '2026-10-14 19:30', '儿童绘本风格的提示词合集，10 个场景，直接复制：', { images: [tall(89, '绘本：森林'), tall(54, '绘本：山海')], cats: ['c-prompt'] }),
    T('t23', 'amy_growth', '2026-10-14 12:00', '同一篇内容发三个平台，标题要怎么改？我做了 20 组 A/B 测试：', { cats: ['c-write'] }),
    T('t24', 'nomad_k', '2026-10-13 20:20', '旅行时用 AI 做实时翻译的三个场景：点菜、问路、看病。看病那次真的救命。', {}),
    T('t25', 'pm_notes', '2026-10-13 15:40', '把用户访谈录音交给 AI，让它按「痛点 / 现有替代 / 愿付价格」三栏整理，比我自己听快 5 倍。', { cats: ['c-tool'] }),
    T('t26', 'skill_shop', '2026-10-12 21:00', '一个能自动给文章配图的 Skill，读完文章自己决定配几张、配在哪。', { cats: ['c-skill'], images: [pic(8, '自动配图效果')] }),
    T('t27', 'echo_pod', '2026-10-12 10:30', '最近的感受：AI 让「会提问」变成了一种核心能力。', {}),
    T('t28', 'xiaolan_dev', '2026-10-11 22:15', '定价实验：同一个产品，9.9、29、99 三档，最后 99 卖得最多。', { cats: ['c-solo'] }),
  ];

  const W = (id, acc, saved, title, summary, o = {}) => ({ id, source: 'wechat', author: acc, saved, title, summary, cover: o.cover, status: o.status || '未读', cats: o.cats || [], page: o.page || '已生成', kb: o.kb || null, sections: o.sections || [] });
  const wechatAccounts = { xiaolv: { name: '效率研究室', pic: 175 }, xuexi: { name: '学习小本子', pic: 1010 }, aiwz: { name: 'AI 灶台', pic: 1068 }, chanpin: { name: '产品慢慢聊', pic: 798 } };
  const wechat = [
    W('w01', 'xiaolv', '2026-10-17 21:03', '普通人用 AI 做旅行规划，这 5 个提问模板最好用', '整理了 5 个让 AI 做旅行规划的提问模板，覆盖预算、亲子、自驾等场景，每个都附了真实回答。', { cover: pic(77, '旅行规划'),
      sections: [{ type: '要点', title: '核心结论', items: ['先给 AI 预算、天数、同行人三件事', '让它输出表格而不是长段落', '最后一定追问「哪些安排可能踩坑」'] },
        { type: '步骤', title: '模板 1：预算优先', items: ['写清总预算和不能超的单项', '让 AI 按天列出花费', '要求标注可替换的省钱方案'] },
        { type: '金句', text: '把需求说清楚，比换一个更强的模型有用十倍。' }, { type: '数据', title: '实测', items: ['5 个模板 × 3 个城市', '每份行程平均省 2.5 小时'] }] }),
    W('w02', 'xuexi', '2026-10-16 22:45', '用 AI 陪孩子写作业，这 3 种问法不会让孩子偷懒', '家长怎么用 AI 辅导作业而不是代写：3 种引导式问法和一个反面例子。', { cover: pic(24, '亲子学习'), status: '已读', cats: ['c-write'],
      sections: [{ type: '要点', title: '3 种问法', items: ['「先别告诉我答案，给我一个提示」', '「我这样想对吗？哪里有问题」', '「出一道类似的题让我练」'] }, { type: '金句', text: '让 AI 当老师，而不是当答案机。' }] }),
    W('w03', 'aiwz', '2026-10-15 20:00', '开源「小路标」提示语，解决 Agent 跑过头了的老毛病', '给 Agent 加一套小路标提示语，明确任务状态，避免它一直推荐下一步、白白消耗额度。', { cover: pic(57, '小路标提示语'), page: '生成中' }),
    W('w04', 'chanpin', '2026-10-14 08:30', '为什么大多数 AI 产品活不过一年', '从留存数据看 AI 产品的三个通病：新鲜感驱动、没有工作流嵌入、定价跟不上成本。', { cover: pic(43, '留存曲线') }),
  ];

  const X = (id, a, saved, title, text, n, o = {}) => ({ id, source: 'xhs', author: a, saved, title, text, likes: o.likes || 1200, images: (o.pics || []).slice(0, n).map((pid, k) => pic(pid, `${title.slice(0, 6)} ${k + 1}`, 900, o.tall ? 1200 : 1100)), status: '未读', cats: o.cats || [], comments: o.cmts || [] });
  // 收藏时存下的评论：CM 是别人的（没有头像图的用字母头像），ME 是作者自己回的
  const CM = (name, pic, text, time, like, tone) => ({ name, pic, tone, text, time, like }), ME = (text, time, like) => ({ self: true, text, time, like });
  const xhsAuthors = { taozi: { name: '桃子的小厨房', pic: 1080 }, miao: { name: '一只设计喵', pic: 593 }, lvxing: { name: '周末去哪儿', pic: 1011 }, shuma: { name: '数码小白', pic: 816 } };
  const xhs = [
    X('x01', 'taozi', '2026-10-17 19:40', '用 AI 生成一周晚餐菜单，附采购清单', '冰箱里剩什么就告诉它，它会排一周不重样的晚餐～\n#AI生活 #做饭', 4, { pics: [63, 102, 42, 30], hue: 0, likes: 3400, tall: true, cmts: [
      CM('吃不胖的小林', 64, '求问用的哪个 AI？我让它排的菜单总是很复杂，做不来', '1天前', 86), ME('用的豆包～提问模板在第 4 张图，记得加一句「每道菜不超过 30 分钟」', '1天前', 52),
      CM('周末厨房', 91, '试了一下真的好用，采购清单直接拿去超市，一样没漏', '22小时前', 31), CM('momo', 177, '能出一期减脂版吗', '20小时前', 12), ME('有的！主页置顶那篇就是减脂版', '19小时前', 9),
      CM('番茄不加糖', null, '冰箱只剩鸡蛋和土豆，它给我排了五天不重样，服了', '15小时前', 230, 2), CM('阿雅', 338, '收藏了，周末试试', '9小时前', 3),
      CM('Leo', 433, '提示词能发一下文字版吗？图片里的字有点小', '6小时前', 7), CM('小鹿乱撞', 447, '一个人住也能用吗？分量会不会太多', '4小时前', 2), ME('跟它说「一人份」就行，它会按一个人的量算', '3小时前', 5)] }),
    X('x02', 'miao', '2026-10-17 12:10', '免费替代付费抠图软件的 3 个网站', '付费抠图一年好几百，这 3 个免费的完全够用 ✂️', 2, { pics: [21, 40], hue: 320, likes: 8800, cats: ['c-tool'], cmts: [
      CM('设计小白', 453, '第二个网站好用！头发丝都抠得很干净', '2天前', 64), CM('Tina', 473, '可以商用吗？', '1天前', 18), ME('前两个可以商用，第三个只能个人用，图里写了～', '1天前', 21), CM('阿杰', 494, '终于不用开 PS 了', '20小时前', 9)] }),
    X('x03', 'lvxing', '2026-10-16 09:00', 'AI 帮我规划的京都三日游，零踩坑', '附完整提问模板，直接复制就能用', 5, { pics: [78, 76, 57, 77, 58], hue: 160, likes: 5200, tall: true, cmts: [
      CM('小樱桃', 550, '十月去合适吗？会不会人很多', '2天前', 40), ME('十月底红叶刚开始，人还行，清水寺最好早上 8 点前到', '2天前', 33), CM('Kevin', 603, '按你的模板问了一遍，连哪天去伏见稻荷人少都排好了', '1天前', 15)] }),
    X('x04', 'shuma', '2026-10-15 21:00', 'Mac 上 5 个免费 AI 小工具，装了就离不开', '第 3 个真的绝', 3, { pics: [60, 9, 26], hue: 210, likes: 12000 }),
    X('x05', 'taozi', '2026-10-14 18:30', '让 AI 当营养师，一周减脂餐不重样', '热量都算好了', 3, { pics: [102, 63, 42], hue: 30, likes: 2100, tall: true }),
    X('x06', 'miao', '2026-10-13 15:20', '小红书封面一键生成提示词', '5 种风格合集', 2, { pics: [82, 25], hue: 280, likes: 9900, cats: ['c-prompt'] }),
    X('x07', 'lvxing', '2026-10-12 20:00', '带爸妈出国旅游，AI 帮我做的行程单', '老人友好版，每天走路不超过 8000 步', 4, { pics: [74, 46, 66, 29], hue: 120, likes: 4300, tall: true }),
    X('x08', 'shuma', '2026-10-12 11:00', 'iPhone 隐藏功能：实况文本一键提取图片文字', '很多人不知道', 2, { pics: [3, 26], hue: 240, likes: 21000 }),
    X('x09', 'taozi', '2026-10-11 18:00', '用 AI 给剩菜想新做法，一周不浪费', '冰箱清空计划', 3, { pics: [30, 102, 63], hue: 15, likes: 1800, tall: true }),
    X('x10', 'miao', '2026-10-10 09:30', '免费可商用的字体网站合集', '设计师私藏', 2, { pics: [20, 24], hue: 300, likes: 15000, cats: ['c-tool'] }),
  ];

  // 平台上的视频跟着自己的平台走（抖音、哔哩哔哩、YouTube）；「视频」只放自己拖进来的视频文件（数据-文件.js）
  const V = (id, src, a, saved, title, summary, dur, o = {}) => ({ id, source: src, author: a, saved, title, summary, dur, cover: o.tall ? pic(o.cover || 8, title.slice(0, 8), 1080, 1920) : pic(o.cover || 8, title.slice(0, 8), 1280, 720), status: '未读', cats: o.cats || [], transcript: o.transcript || [] });
  const douyinAuthors = { zhou: { name: '科技老周', pic: 96 } }, biliAuthors = { xiaoyu: { name: '小鱼说 AI', pic: 881 } }, ytAuthors = { mkbit: { name: 'Mike Builds', handle: 'mikebuilds', pic: 1005 } };
  // 抖音「三分钟看懂…长记忆」这条的文字稿是全的（整段识别完的样子，一句一行），详情里能一直往下滚，看视频停在顶上、文字稿从它底下滚过去
  const longMemory = [
    ['00:00', '大家好，我是老周，今天用三分钟讲清楚一件事。'],
    ['00:04', '最近好几个模型都上了「长记忆」，很多人问我这到底有什么用。'],
    ['00:08', '还有人担心，它会不会把我说过的话全记下来。'],
    ['00:12', '先说结论，长记忆最适合要跟 AI 合作好几周的事。'],
    ['00:17', '什么叫长记忆？就是开一个新对话，它还记得你以前说过的东西。'],
    ['00:22', '以前每开一个新窗口，都得把背景从头再讲一遍。'],
    ['00:27', '现在它会自己记住一些要点，比如你是做什么的、喜欢什么风格。'],
    ['00:32', '注意，它记的是要点，不是把聊天记录一字不差存下来。'],
    ['00:37', '而且记什么、不记什么，是它自己判断的，不一定准。'],
    ['00:42', '那什么事最适合用它？我分三类说。'],
    ['00:46', '第一类，跨好几周的长期项目。'],
    ['00:50', '你今天定了方向，下周再来，不用重新交代。'],
    ['00:55', '它会接着上次的进度往下走，省掉很多来回。'],
    ['01:00', '我自己最常用的就是这个。'],
    ['01:05', '比如写一本书，它能记住你前面定好的人物设定。'],
    ['01:10', '第三章写到一半卡住了，直接说「接着写」就行。'],
    ['01:14', '第二类，有固定习惯的日常任务。'],
    ['01:18', '比如每周写周报，它记得你的格式、你们组的叫法。'],
    ['01:23', '你只要把这周做了什么丢给它，剩下的它来排。'],
    ['01:28', '第三类，学东西。'],
    ['01:31', '它记得你学到哪一课了、哪些地方老出错。'],
    ['01:36', '下次出题，就专挑你的薄弱点。'],
    ['01:40', '说完好处，再说三个要小心的地方。'],
    ['01:44', '第一，它会记错。'],
    ['01:47', '你随口说过一句「我不吃辣」，它可能当成你一辈子的口味。'],
    ['01:53', '第二，旧的记忆会干扰新的事。'],
    ['01:57', '你换了工作，它还按老公司的情况给你出主意。'],
    ['02:02', '第三，也是最重要的：隐私。'],
    ['02:06', '长记忆开着，你聊过的事它都可能拿去当记忆。'],
    ['02:10', '一定去设置里看一下，哪些记忆你不想让它留着。'],
    ['02:15', '一般在设置里「个性化」或者「记忆」那一栏。'],
    ['02:19', '点进去能看到它记了你哪些事，一条一条列着。'],
    ['02:24', '不想要的，点一下就能删掉。'],
    ['02:28', '公司的机密、家人的病情、证件号码这类，最好一开始就别说。'],
    ['02:34', '实在要说，就用「临时对话」，那种对话不会进记忆。'],
    ['02:39', '还有个小技巧：直接跟它说「记住这个」或者「忘掉这个」。'],
    ['02:45', '它会照做，比自己去设置里翻要快。'],
    ['02:49', '最后总结一下。'],
    ['02:52', '长期的、要接着上下文做的事，开着长记忆，省心。'],
    ['02:57', '一次性的问题，或者涉及隐私的，用临时对话。'],
    ['03:02', '每个月抽五分钟，去记忆列表里清一清。'],
    ['03:07', '好，今天就到这，有问题评论区见。'],
  ].map(([t, text]) => ({ t, text }));
  const videos = [
    V('v01', 'douyin', 'zhou', '2026-10-17 16:22', '三分钟看懂：新模型的「长记忆」到底有什么用', '长记忆适合长期项目，要注意隐私设置。', '3:12', { cover: 8, tall: true, transcript: longMemory }),
    V('v02', 'bili', 'xiaoyu', '2026-10-15 20:00', '我用 AI 剪了一个月视频，真实感受', '节省时间但需要人工把关节奏。', '12:40', { cover: 117 }),
    V('v03', 'douyin', 'zhou', '2026-10-13 19:30', '本地大模型入门：8G 内存也能跑', '选小模型、开量化、关后台。', '1:05', { cover: 60, tall: true }),
    V('y01', 'youtube', 'mkbit', '2026-10-16 23:10', 'I built a menu bar app in one weekend with AI', '一个周末用 AI 做出 Mac 菜单栏小工具：先写清楚要什么，再让 AI 一步步做，每步都自己跑一遍。', '18:22', { cover: 0, cats: ['c-solo'],
      transcript: [{ t: '00:40', text: '我先花了半小时只写需求，一行代码都没写。' }, { t: '06:15', text: '每做完一步我都自己点一遍，不让 AI 一口气做完。' }, { t: '15:30', text: '最后上架用了两天，比写代码还久。' }] }),
    V('y02', 'youtube', 'mkbit', '2026-10-11 09:00', 'The only 3 AI tools I still pay for', '用了一年 AI 工具，最后只留下三个付费的，其余都换成了免费替代。', '11:05', { cover: 2, cats: ['c-tool'] }),
  ];

  // Reddit：标题和正文是英文，摘要和阅读页由 AI 翻译整理；作者是发帖的人，帖子在哪个版块写在 sub
  const RD = (id, a, sub, saved, title, summary, o = {}) => ({ id, source: 'reddit', author: a, sub, saved, title, summary, score: o.score || 420, comments: o.comments || 36, cover: o.cover, status: o.status || '未读', cats: o.cats || [], page: '已生成', sections: o.sections || [] });
  const redditUsers = { llama_dad: { name: 'llama_dad', handle: 'llama_dad', pic: 1062 }, quietpixel: { name: 'quietpixel', handle: 'quietpixel', pic: 433 }, solo_ship: { name: 'solo_ship', handle: 'solo_ship', pic: 1074 } };
  const reddit = [
    RD('rd01', 'llama_dad', 'r/LocalLLaMA', '2026-10-18 06:30', 'Running a 2B embedding model on an 8GB MacBook Air — my setup', '在 8G 内存的 MacBook Air 上跑 2B 向量模型：用量化版、一次只处理一小批、晚上跑。', { score: 1820, comments: 214, cats: ['c-tool'],
      sections: [{ type: '要点', title: '他的做法', items: ['用量化过的模型，内存占用从 9G 降到 3G', '一次只处理 16 条，风扇基本不转', '把向量化排到夜里跑'] }, { type: '金句', text: 'Slow is fine if it runs while you sleep.' }] }),
    RD('rd02', 'quietpixel', 'r/StableDiffusion', '2026-10-17 13:12', 'Golden hour prompts that actually work (with side-by-sides)', '黄昏光线提示词实测：写清楚光从哪来、什么颜色，比堆形容词有用。', { score: 960, comments: 88, cover: pic(64, '黄昏对比'), cats: ['c-prompt'],
      sections: [{ type: '要点', title: '三个关键词', items: ['backlight（逆光）', 'warm rim light（暖色轮廓光）', 'low sun, long shadows（低角度太阳、长影子）'] }] }),
    RD('rd03', 'solo_ship', 'r/SideProject', '2026-10-15 21:40', 'Year one of my one-person SaaS: $0 → $3.2k MRR, what I would do differently', '一人 SaaS 第一年复盘：先找付费用户、定价别太低、每周公开写进展。', { score: 2400, comments: 301, cats: ['c-solo'], status: '标星',
      sections: [{ type: '步骤', title: '重来一次会怎么做', items: ['先手动服务 10 个付费用户', '一开始就定 29 美元，不做 5 美元档', '每周五发一篇进展'] }] }),
    RD('rd04', 'llama_dad', 'r/macapps', '2026-10-12 08:05', 'Small Mac apps that replaced paid ones for me', '换掉付费软件的几个 Mac 小工具：截图、剪贴板、窗口管理。', { score: 640, comments: 120, cats: ['c-tool'] }),
  ];

  // Instagram：图文帖子，和小红书一样用瀑布流；标题取文案第一句
  const IG = (id, a, saved, title, text, pics, o = {}) => ({ id, source: 'ins', author: a, saved, title, text, likes: o.likes || 2400, images: pics.map((pid, k) => pic(pid, `${title.slice(0, 6)} ${k + 1}`, 900, o.sq ? 900 : 1125)), status: '未读', cats: o.cats || [], comments: o.cmts || [] });
  const insAuthors = { kinroom: { name: 'kin.room', handle: 'kin.room', pic: 1027 }, filmday: { name: 'film.everyday', handle: 'film.everyday', pic: 823 }, typecafe: { name: 'type.cafe', handle: 'type.cafe', pic: 669 } };
  const ins = [
    IG('ig01', 'filmday', '2026-10-18 07:20', 'Golden hour, Shanghai', 'Golden hour on Wukang Road 🌇 shot on Portra 400.\n#filmphotography #goldenhour', [22, 64, 91], { likes: 18400, cats: ['c-prompt'], cmts: [
      CM('mika.frames', 660, 'This light is unreal 😍', '1天前', 120), CM('jt.analog', 777, 'Which camera did you use?', '1天前', 24), ME('Nikon FM2 + Portra 400, nothing fancy 🙌', '1天前', 31),
      CM('wander.lens', 786, 'Saving this for my Shanghai trip next month', '20小时前', 6)] }),
    IG('ig02', 'kinroom', '2026-10-16 19:05', 'Small desk, big ideas', 'A tiny corner that does everything. Lamp + one plant + nothing else.\n#desksetup #minimal', [0, 2], { likes: 7600, sq: true }),
    IG('ig03', 'typecafe', '2026-10-14 10:40', 'Free fonts for this week', 'Five free fonts we keep coming back to — swipe for pairings ➡️\n#typography #freefonts', [20, 24, 26, 39], { likes: 12200, cats: ['c-tool'], cmts: [CM('pixel.pine', 836, 'The second pairing is so good', '3天前', 44), CM('studio.nori', 883, 'Are these free for commercial use?', '2天前', 12)] }),
    IG('ig04', 'filmday', '2026-10-11 18:30', 'Rainy evening in Kyoto', 'Kyoto in the rain is a different city.\n#kyoto #35mm', [57, 78], { likes: 9300 }),
  ];

  const web = [
    { id: 'n01', source: 'web', author: 'sspai', site: '少数派', saved: '2026-10-16 14:30', title: '这个浏览器隐藏功能，90% 的人都不知道', summary: '分屏、标签分组和页面内翻译三个隐藏功能，以及打开方法。', status: '未读', cats: [], page: '已生成', sections: [{ type: '要点', title: '三个隐藏功能', items: ['分屏：两个网页并排看', '标签分组：按项目收起几十个标签', '页面内翻译：选中一段就能翻'] }] },
    { id: 'n02', source: 'web', author: 'blog', site: '某产品博客', saved: '2026-10-12 10:00', title: '从 0 搭一个个人知识库：我的三次失败', summary: '工具不是问题，坚持入库的成本才是。', status: '已读', cats: ['c-write'], page: '已生成', sections: [] },
  ];

  const items = [...tweets, ...reddit, ...wechat, ...xhs, ...ins, ...videos, ...web];
  items.forEach(it => {
    const s = it.status;
    it.read = s !== '未读'; it.starred = s === '标星'; it.trashed = s === '不要了'; it.proc = it.proc || 'done';
    delete it.status;
  });
  items.forEach((it, i) => { it.path = `~/himind资料库/内容/${it.saved.slice(0, 10)}-${String(i + 1).padStart(4, '0')}-${(it.title || it.text).replace(/\s+/g, '').slice(0, 12)}/正文.md`; });

  window.HMC = { img, pic, authors, categories, items, wechatAccounts, xhsAuthors, redditUsers, insAuthors, douyinAuthors, biliAuthors, ytAuthors, deleted: [] };
})();
