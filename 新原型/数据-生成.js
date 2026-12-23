/* PROTOTYPE — 生成大规模样例数据：1,236 位 X 作者、五千多条推文，以及其他平台各十几到几十条。
   用固定的随机种子，每次打开都一样；图片来自免费图库 picsum.photos（Unsplash 授权） */
(function () {
  const C = window.HMC;
  let seed = 20261018;
  const rnd = () => { seed = seed + 0x6D2B79F5 | 0; let t = Math.imul(seed ^ seed >>> 15, 1 | seed); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };
  const pick = a => a[Math.floor(rnd() * a.length)];
  const chance = p => rnd() < p;
  const int = (a, b) => a + Math.floor(rnd() * (b - a + 1));

  // —— 图片池：头像（人像、动物、物件）与配图（风景、城市、桌面、食物），都核对过存在
  const AVATARS = [64, 65, 823, 821, 822, 838, 839, 1014, 1005, 1011, 646, 669, 777, 778, 996, 978, 1010, 447, 338, 660, 237, 433, 1025, 1062, 837, 659, 718, 582, 1074, 1084, 219, 1003, 431, 425, 403, 486, 1068, 798, 696, 152, 360, 429, 30, 63, 367, 454, 435, 96, 175, 357, 815, 824, 755, 881];
  const MEDIA = [0, 1, 2, 3, 4, 5, 7, 8, 9, 20, 36, 48, 60, 180, 201, 252, 366, 445, 488, 490, 526, 527, 528, 529, 531, 532, 533, 534, 668, 885, 102, 292, 312, 493, 766, 835, 999, 1060,
    42, 43, 49, 61, 164, 193, 212, 257, 259, 288, 299, 308, 322, 405, 410, 411, 419, 428, 437, 441, 670, 690, 692, 743, 818, 859, 864,
    10, 11, 13, 15, 16, 17, 28, 29, 46, 54, 62, 74, 77, 83, 124, 128, 142, 162, 165, 176, 184, 206, 229, 231, 256, 287, 296, 323, 327, 381, 384, 393, 412, 426, 434, 456, 469, 477, 482, 484, 509, 519, 523, 558, 564, 573, 575, 583, 610, 645, 651, 664, 676, 678, 684, 688, 702, 717, 724, 849, 851, 871, 894, 901, 906, 929, 935, 961, 973, 980, 1015, 1016, 1018, 1036, 1057];
  const TALL = [75, 57, 514, 736, 740, 742, 512, 806, 870, 873];
  const pic = (id, w = 1200, h = 800) => ({ label: '', src: `https://picsum.photos/id/${id}/${w}/${h}`, w, h });
  C.AVATARS = AVATARS; C.MEDIA = MEDIA;

  // —— 作者名：中文按词拼，顺带记下拼音首字母（作者目录 A–Z 分组、拼音首字母搜索用）
  const TOPIC = [['AI', 'ai'], ['产品', 'cp'], ['设计', 'sj'], ['效率', 'xl'], ['增长', 'zz'], ['代码', 'dm'], ['摄影', 'sy'], ['旅行', 'lx'], ['读书', 'ds'], ['投资', 'tz'], ['写作', 'xz'], ['健身', 'js'], ['料理', 'll'], ['播客', 'bk'], ['创业', 'cy'], ['数据', 'sj'], ['运营', 'yy'], ['营销', 'yx'], ['插画', 'ch'], ['音乐', 'yy'], ['电影', 'dy'], ['咖啡', 'kf'], ['手账', 'sz'], ['编程', 'bc'], ['硬件', 'yj'], ['科技', 'kj'], ['副业', 'fy'], ['留学', 'lx'], ['育儿', 'ye'], ['家居', 'jj'], ['理财', 'lc'], ['职场', 'zc'], ['心理', 'xl'], ['语言', 'yy'], ['宠物', 'cw']];
  const SUF = [['研究所', 'yjs'], ['笔记', 'bj'], ['日记', 'rj'], ['实验室', 'sys'], ['工坊', 'gf'], ['观察', 'gc'], ['小站', 'xz'], ['研习社', 'yxs'], ['情报局', 'qbj'], ['杂货铺', 'zhp'], ['手记', 'sj'], ['周刊', 'zk'], ['指南', 'zn'], ['课堂', 'kt'], ['俱乐部', 'jlb'], ['频道', 'pd']];
  const PRE = [['阿', 'a'], ['小', 'x'], ['老', 'l'], ['大', 'd']];
  const GIV = [['木', 'm'], ['鱼', 'y'], ['白', 'b'], ['周', 'z'], ['林', 'l'], ['夏', 'x'], ['叶', 'y'], ['舟', 'z'], ['禾', 'h'], ['野', 'y'], ['北', 'b'], ['南', 'n'], ['橙', 'c'], ['桃', 't'], ['柚', 'y'], ['糖', 't'], ['七', 'q'], ['九', 'j'], ['一', 'y'], ['安', 'a'], ['墨', 'm'], ['言', 'y'], ['川', 'c'], ['乔', 'q']];
  const EN = ['Kevin', 'Lena', 'Mia', 'Leo', 'Ryan', 'Ivy', 'Noah', 'Zoe', 'Max', 'Ada', 'Iris', 'Jay', 'Tom', 'Eva', 'Ken', 'Luna', 'Owen', 'Ruby', 'Sam', 'Yuki', 'Theo', 'Nina', 'Alex', 'Cleo'];
  const EN2 = ['Studio', 'Lab', 'Notes', 'Wang', 'Chen', 'Li', 'Zhang', 'Liu', 'Lin', 'Daily', 'Works', 'HQ'];
  const HW = ['ai', 'design', 'tools', 'notes', 'lab', 'daily', 'studio', 'growth', 'code', 'pm', 'life', 'go', 'hq', 'dev', 'talk', 'pod', 'craft', 'note', 'base', 'hub'];
  function nameGen() {
    const r = rnd();
    if (r < .3) { const [t, tp] = pick(TOPIC), [s, sp] = pick(SUF); return { name: t + s, py: tp + sp, topic: t }; }
    if (r < .55) { const [p, pp] = pick(PRE), [g, gp] = pick(GIV), [t, tp] = pick(TOPIC), [s, sp] = pick(SUF.slice(1, 8)); return { name: `${p}${g}的${t}${s}`, py: pp + gp + 'd' + tp + sp, topic: t }; }
    if (r < .72) { const [p, pp] = pick(PRE), [g, gp] = pick(GIV), [t, tp] = pick(TOPIC); return { name: `${p}${g}说${t}`, py: pp + gp + 's' + tp, topic: t }; }
    if (r < .9) { const a = pick(EN), b = chance(.6) ? pick(EN2) : ''; return { name: b ? `${a} ${b}` : a, py: (a[0] + (b ? b[0] : '')).toLowerCase(), topic: pick(TOPIC)[0] }; }
    const [t, tp] = pick(TOPIC), [p, pp] = pick(PRE), [g, gp] = pick(GIV); return { name: `${t}${p}${g}`, py: tp + pp + gp, topic: t };
  }

  const authors = C.authors, names = new Set(Object.values(authors).map(a => a.name)), handles = new Set(Object.keys(authors));
  const TOTAL_AUTHORS = 1236;
  while (Object.keys(authors).length < TOTAL_AUTHORS) {
    const g = nameGen();
    if (names.has(g.name)) continue;
    const w1 = pick(HW), w2 = pick(HW.filter(w => w !== w1));
    let hd = chance(.5) ? `${w1}_${w2}` : `${g.py.slice(0, 6)}${chance(.5) ? int(1, 99) : ''}`;
    while (handles.has(hd)) hd += int(0, 9);
    names.add(g.name); handles.add(hd);
    authors[hd] = { name: g.name, handle: hd, py: g.py, topic: g.topic, pic: chance(.3) ? pick(AVATARS) : null, tone: int(0, 5), bio: `关于${g.topic}，记录和分享`, banner: pick(MEDIA), gen: true };
  }
  Object.values(authors).forEach(a => { a.letter = /^[a-z]/i.test(a.py || a.name) ? (a.py || a.name)[0].toUpperCase() : '#'; });

  // —— 推文：开头一句 + 正文一句，按作者擅长的话题拼出来
  const X = ['效率', '设计', '写作', '提示词', '副业', '产品', '播客剪辑', '旅行规划', '记账', '读书笔记', '学英语', '健身计划', '做饭', '摄影后期', '编程入门', '理财', '知识管理', '时间管理', '短视频', '公众号写作', 'AI 绘画', '会议纪要', '求职', '带娃'];
  const HOOK = ['花了一个周末把{x}彻底整理了一遍，结论先放这：', '{x}最容易被忽略的一步，其实是最开始的那一步。', '试了市面上 {n} 个{x}工具，最后留下来的只有 2 个。', '分享一个我每天都在用的{x}小技巧：',
    '关于{x}，我踩过最贵的坑是这个。', '如果只能推荐一个{x}方法，我会推荐这个。', '{x}新手最常问的 {n} 个问题，一次说清楚：', '这个{x}的思路太妙了，收藏起来慢慢看。', '用 AI 做{x}一个月，真实感受：',
    '把{x}的流程画成了一张图，比文字清楚多了。', '刚发现的{x}宝藏网站，全部免费。', '{x}这件事，我现在的做法和三年前完全不一样了。', '{n} 个让{x}变轻松的小习惯，第 3 个最有用。', '很多人问我{x}怎么入门，统一回复一下。'];
  const BODY = ['核心就三步：先定目标，再拆小，最后每周复盘一次。', '关键是别一开始就追求完美，先做出能用的版本。', '我把清单贴在下面，按顺序做就行。', '省下来的时间，我拿去做了更重要的事。',
    '最大的收获不是工具，而是想清楚了自己真正要什么。', '评论区有人问细节，我单独写了一条。', '数据也放出来了：一个月下来节省了大约 {h} 小时。', '适合刚入门的朋友，老手可以直接跳到第 {k} 条。',
    '附上我自己的模板，拿去改改就能用。', '注意：免费额度每天有限，用完要等第二天。', '链接放在第一条回复里。', '如果你也在纠结，可以先从最小的一步开始。', '别迷信工具，先把要解决的问题写清楚。', '我会持续更新这条，欢迎补充。'];
  const REPLY = ['收藏了', '太实用了', '求链接', '第二点深有同感', '这个方法我也在用', '有没有中文版？', '感谢分享！', '马上试试', '能展开讲讲第三点吗', '已转给同事'];
  const fill = s => s.replace('{x}', pick(X)).replace('{n}', int(3, 12)).replace('{h}', int(6, 40)).replace('{k}', int(3, 8));
  const CAT = { AI: 'c-tool', 效率: 'c-tool', 科技: 'c-tool', 设计: 'c-prompt', 插画: 'c-prompt', 摄影: 'c-prompt', 写作: 'c-write', 运营: 'c-write', 营销: 'c-write', 副业: 'c-solo', 创业: 'c-solo', 编程: 'c-skill', 代码: 'c-skill' };

  // 收藏时间：2025-04-01 到 2026-10-11，越近越密
  const START = new Date('2025-04-01T08:00:00').getTime(), END = new Date('2026-10-11T08:00:00').getTime();
  const stamp = ms => { const d = new Date(ms); const p = n => String(n).padStart(2, '0'); return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}`; };

  const gen = Object.values(authors).filter(a => a.gen);
  const weights = gen.map((_, i) => 1 / Math.pow(i + 3, .85));
  const wsum = weights.reduce((a, b) => a + b, 0);
  const tweets = [];
  let k = 0;
  gen.forEach((a, i) => {
    const n = Math.max(1, Math.round(weights[i] / wsum * 5300));
    for (let j = 0; j < n; j++) {
      const ms = END - (END - START) * Math.pow(rnd(), 1.6);
      const saved = stamp(ms);
      const nImg = chance(.36) ? pick([1, 1, 1, 1, 2, 2, 3, 4]) : 0;
      const images = Array.from({ length: nImg }, () => { if (nImg === 1 && chance(.18)) { const id = pick(TALL); return pic(id, 900, 1200); } return pic(pick(MEDIA)); });
      const text = fill(pick(HOOK)) + '\n\n' + fill(pick(BODY)) + (chance(.25) ? ` #${a.topic}` : '');
      const like = Math.round(Math.pow(rnd(), 3) * 9000) + int(5, 80);
      const replies = chance(.18) ? Array.from({ length: int(1, 4) }, (_, r) => ({ id: 'r' + r, author: chance(.3) ? a.handle : pick(gen).handle, self: false, text: pick(REPLY), time: int(1, 20) + '小时前', like: int(0, 60) })) : [];
      replies.forEach(r => { r.self = r.author === a.handle; });
      const recent = ms > END - 4 * 864e5;
      tweets.push({ id: 'g' + (k++), source: 'tweet', author: a.handle, saved, published: saved, text, images,
        stats: { reply: Math.round(like / int(8, 30)), repost: Math.round(like / int(3, 9)), like, view: HM.num(like * int(20, 90)) },
        cats: chance(.22) && CAT[a.topic] ? [CAT[a.topic]] : [], read: !(recent && chance(.55)), starred: chance(.03), trashed: chance(.006), thread: [], replies, kb: null, proc: 'done' });
    }
  });
  tweets.sort((x, y) => y.saved.localeCompare(x.saved));
  tweets.slice(0, 80).forEach((t, i) => { if (i === 17 || i === 52) t.proc = 'running'; });
  C.items.push(...tweets);

  // —— 其他来源也补到几十条，列表才像真的
  const titleOf = () => fill(pick(['普通人用 AI 做{x}，这 {n} 个方法最好用', '{x}入门：一篇讲清楚', '我用 {n} 个月把{x}做成了习惯', '关于{x}，你可能一直做错了', '{n} 个免费的{x}工具，亲测好用', '{x}复盘：做对了什么，做错了什么']));
  const summaryOf = () => fill(pick(['整理了 {n} 个实用做法，每个都附了真实例子。', '从最常见的误区讲起，最后给一份可以直接照做的清单。', '作者用 {n} 个月的数据说明了一件事：先做最小的版本。', '适合刚开始接触{x}的人，老手可以直接看第三部分。']));
  const accounts = { xiaolv: 0, xuexi: 0, aiwz: 0, chanpin: 0 };
  ['橙子读书', '小林的职场笔记', '数据之美', '一人公司研究所', '摄影日课', '理财小白'].forEach((n, i) => { const key = 'wx' + i; C.wechatAccounts[key] = { name: n, pic: chance(.5) ? pick(AVATARS) : null, tone: i }; accounts[key] = 0; });
  const at = (from, to) => stamp(from + (to - from) * Math.pow(rnd(), 1.4));
  const span = [new Date('2026-03-01T08:00:00').getTime(), new Date('2026-10-14T08:00:00').getTime()];
  for (let i = 0; i < 44; i++) {
    C.items.push({ id: 'gw' + i, source: 'wechat', author: pick(Object.keys(accounts)), saved: at(...span), title: titleOf(), summary: summaryOf(), cover: pic(pick(MEDIA), 960, 640),
      cats: chance(.2) ? [pick(['c-write', 'c-solo', 'c-tool'])] : [], page: '已生成', kb: null, sections: [{ type: '要点', title: '核心结论', items: [fill('先想清楚{x}要解决什么问题'), '从最小的一步开始，每周复盘一次', '把做法写成清单，下次直接照做'] }], read: chance(.7), starred: chance(.05), trashed: false, proc: 'done' });
  }
  ['柠檬的料理日常', '旅行家小北', '手账研习社', 'Mia 的设计日记', '健身打卡日记', '读书的阿夏', '数码阿木', '家居灵感集'].forEach((n, i) => { C.xhsAuthors['xh' + i] = { name: n, pic: pick(AVATARS), tone: i }; });
  const xhsKeys = Object.keys(C.xhsAuthors);
  for (let i = 0; i < 46; i++) {
    const tallOne = chance(.55), n = int(1, 5);
    C.items.push({ id: 'gx' + i, source: 'xhs', author: pick(xhsKeys), saved: at(...span), title: titleOf().slice(0, 22), text: summaryOf() + '\n#' + pick(X), likes: Math.round(Math.pow(rnd(), 2) * 30000) + 200,
      images: Array.from({ length: n }, () => tallOne ? pic(pick(MEDIA), 900, 1200) : pic(pick(MEDIA), 900, int(0, 1) ? 900 : 1100)), cats: chance(.15) ? [pick(['c-prompt', 'c-tool'])] : [], read: chance(.6), starred: chance(.04), trashed: false, proc: 'done' });
  }
  // 平台视频：各平台自己的作者（抖音是竖屏的）
  const vids = (src, map, names, n, tall) => {
    names.forEach((nm, i) => { map[src + i] = { name: nm, pic: chance(.5) ? pick(AVATARS) : null, tone: (i + 2) % 6 }; });
    const keys = Object.keys(map);
    for (let i = 0; i < n; i++) C.items.push({ id: `g${src}${i}`, source: src, author: pick(keys), saved: at(...span), title: titleOf(), summary: summaryOf(), dur: tall ? `${int(0, 2)}:${String(int(5, 59)).padStart(2, '0')}` : `${int(3, 24)}:${String(int(0, 59)).padStart(2, '0')}`,
      cover: tall ? pic(pick(MEDIA), 1080, 1920) : pic(pick(MEDIA), 1280, 720), cats: chance(.15) ? [pick(['c-tool', 'c-solo'])] : [], transcript: [], read: chance(.6), starred: chance(.05), trashed: false, proc: 'done' });
  };
  vids('douyin', C.douyinAuthors, ['小张聊产品', '理财有道', '一分钟学 AI'], 14, true);
  vids('bili', C.biliAuthors, ['极客港', '设计日报', '老玉米学编程'], 11, false);
  vids('youtube', C.ytAuthors, ['Tech Notes Daily', 'Design With Mia', 'Ali Codes'], 9, false);
  // Reddit 和 Instagram 也补到二三十条
  const SUBS = ['r/LocalLLaMA', 'r/ChatGPT', 'r/productivity', 'r/SideProject', 'r/StableDiffusion', 'r/macapps', 'r/Notion'];
  ['byte_wizard', 'mellow_ops', 'notebook_nerd', 'prompt_smith', 'tiny_founder'].forEach((n, i) => { C.redditUsers['ru' + i] = { name: n, handle: n, pic: chance(.4) ? pick(AVATARS) : null, tone: i }; });
  const ruKeys = Object.keys(C.redditUsers);
  for (let i = 0; i < 22; i++) C.items.push({ id: 'grd' + i, source: 'reddit', author: pick(ruKeys), sub: pick(SUBS), saved: at(...span), title: titleOf(), summary: summaryOf(), score: Math.round(Math.pow(rnd(), 2) * 3000) + 12, comments: int(3, 260),
    cats: chance(.2) ? [pick(['c-tool', 'c-prompt', 'c-solo'])] : [], page: '已生成', sections: [{ type: '要点', title: '要点', items: ['先想清楚要解决什么问题', '从最小的一步开始', '每周复盘一次'] }], read: chance(.6), starred: chance(.04), trashed: false, proc: 'done' });
  ['north.light', 'plate.and.pan', 'studio.mono', 'walk.tokyo'].forEach((n, i) => { C.insAuthors['ig' + i] = { name: n, handle: n, pic: pick(AVATARS), tone: i }; });
  const igKeys = Object.keys(C.insAuthors);
  for (let i = 0; i < 24; i++) {
    const sq = chance(.4), n = int(1, 5);
    C.items.push({ id: 'gig' + i, source: 'ins', author: pick(igKeys), saved: at(...span), title: titleOf().slice(0, 22), text: summaryOf() + '\n#' + pick(X), likes: Math.round(Math.pow(rnd(), 2) * 40000) + 300,
      images: Array.from({ length: n }, () => pic(pick(MEDIA), 900, sq ? 900 : 1125)), cats: chance(.15) ? [pick(['c-prompt', 'c-tool'])] : [], read: chance(.6), starred: chance(.04), trashed: false, proc: 'done' });
  }
  const SITES = [['sspai', '少数派'], ['blog', '某产品博客'], ['ifanr', '爱范儿'], ['36kr', '36氪'], ['geekpark', '极客公园'], ['medium', 'Medium'], ['substack', 'Substack'], ['zhihu', '知乎专栏']];
  for (let i = 0; i < 26; i++) {
    const [key, site] = pick(SITES);
    C.items.push({ id: 'gn' + i, source: 'web', author: key, site, saved: at(...span), title: titleOf(), summary: summaryOf(), cats: chance(.2) ? ['c-write'] : [], page: '已生成',
      sections: [{ type: '要点', title: '要点', items: ['先想清楚要解决什么问题', '从最小的一步开始', '每周复盘一次'] }], read: chance(.7), starred: chance(.04), trashed: false, proc: 'done' });
  }

  // —— 压力测试：地址后面加 ?压测=100000，就把推文复制到这么多条（每复制一轮往前挪 600 天），用来复查「几万、十几万条也不卡」。
  //    原型把全部数据放在内存里（模拟数据库）；复制到上百万条时量到的主要是原型自己的内存，不代表正式版
  const stress = +(new URLSearchParams(location.search).get('压测') || 0);
  if (stress) {
    const base = C.items.filter(x => x.source === 'tweet'), p2 = n => String(n).padStart(2, '0');
    const back = (s, days) => { const d = new Date(s.replace(' ', 'T')); d.setDate(d.getDate() - days); return `${d.getFullYear()}-${p2(d.getMonth() + 1)}-${p2(d.getDate())} ${p2(d.getHours())}:${p2(d.getMinutes())}`; };
    let n = base.length;
    for (let k = 1; n < stress; k++) for (const x of base) { if (n >= stress) break; n++; C.items.push({ ...x, id: `${x.id}~${k}`, saved: back(x.saved, 600 * k), published: back(x.published, 600 * k), read: true, starred: false, cats: [], proc: 'done' }); }
  }

  C.items.forEach((it, i) => { if (!it.path) it.path = `~/himind资料库/内容/${it.saved.slice(0, 10)}-${String(i + 1).padStart(5, '0')}/正文.md`; });
})();
