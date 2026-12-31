# 网页检查：设置的「统计」（browserCheck.sh 拼进来跑，统计页第 01～05 张，照用户看过的小样）。
# 收藏各时间段、最近 30 天、各来源、整理、收藏最多的作者、媒体：数字和假后台存着的对得上（假后台把最新存的那一条当成「现在」，见 fakeStats.ts）；
# 媒体占多大照已用空间，没数完写「—」、数完自己换上；AI 处理照假后台摆的数（fakeStats.ts），语义搜索没开写「未打开」；
# 知识库照假后台摆的数（statsKnowledge），没报过花了多少没有「费用」，一次都没拆过整组没有；
# 占用空间照已用空间分六段、写磁盘剩余，「重新计算」叫后台重数，数得慢时先画上回的；
# 后台与备份：后台开了多久、重启几次照假后台摆的（statsService），插件、备份照设置「收集」「备份」两页的假后台；
# 量画出来的：数字等宽、表里一列上下右边对齐、柱子照最多的那天顶满、细条照第一位顶满、名字从同一条线开始、字不贴卡片边；
# 还没读到写「—」、后台回来接着读；新存的、删掉的回来再看跟上；一条都没有时不画出满格。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
stats_helpers() {
  # 侧栏先只画出 X，来源名单到了才补齐；下面一装上就记侧栏的顺序，记早了只有 [x]，「来源」那条对不上
  # （云端检查第 02 张：云端和本地虚拟机上都撞到过，没过时印出 order 只有 ["x"]）。等存着的来源侧栏都列出来再装
  expect "侧栏把存着的来源都列出来了（检查自己的准备）" \
    "(() => { const have = new Set([...document.querySelectorAll('.sb-nav [data-source]')].map((el) => el.dataset.source)); \
    return window.__fakeShell.items.filter((item) => !item.trashed).every((item) => have.has(item.source)); })()"
  ab eval "$(cat $here/settingsHelpers.js)" >/dev/null
  ab eval "$(cat <<'JS'
window.__st = (() => {
  const T = window.__set, F = () => window.__fakeShell, $ = T.$, $$ = T.$$;
  // 侧栏来源的顺序：打开设置以前记下（设置开着时侧栏换成设置的目录）
  const order = $$('.sb-nav [data-source]').map((el) => el.dataset.source);
  const box = (el) => el.getBoundingClientRect();
  const near = (a, b) => Math.abs(a - b) < 0.6;
  const tile = (group, label) => $(`.settings [data-group="${group}"] [data-tile="${label}"] .stat-big`)?.textContent ?? '';
  const num = (text) => Number(text.replace(/,/g, ''));
  const kept = () => F().items.filter((item) => !item.trashed);
  // 假后台的「现在」：最新存的那一条（fakeStats.ts）；从它那天零点往前数
  const now = () => new Date(Math.max(...kept().map((item) => Date.parse(item.saved_at))));
  const midnight = (back) => { const at = now(); return new Date(at.getFullYear(), at.getMonth(), at.getDate() - back).getTime(); };
  const since = (start) => kept().filter((item) => Date.parse(item.saved_at) >= start).length;
  const card = (group) => $(`.settings [data-group="${group}"] .set-card`);
  const days = () => $$('.settings .stat-day');
  const dayCounts = () => days().map((d) => num(d.dataset.tip.split('　')[1].replace(' 条', '')));
  const rows = (group = '来源') => $$(`.settings [data-group="${group}"] .stat-row:not(.stat-head)`);
  const head = (group = '来源') => $(`.settings [data-group="${group}"] .stat-head`);
  const cells = (row) => [...row.querySelectorAll('.stat-cell')];
  const authors = () => $$('.settings [data-group="作者"] .stat-author');
  const groups = () => $$('.settings > .set-group').map((g) => g.dataset.group);
  // 字从哪开始：第一段字（不算前面的图标）
  const textLeft = (el) => {
    const walk = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
    let node = walk.nextNode();
    while (node && !node.textContent.trim()) node = walk.nextNode();
    if (!node) return NaN;
    const r = document.createRange();
    r.selectNodeContents(node);
    return [...r.getClientRects()].find((b) => b.width)?.left ?? NaN;
  };
  // 表：每一列表头和每一行的数字右边对齐，最右一列贴着卡片右边往里 16
  const columns = (group = '来源') => {
    const c = box(card(group)), heads = cells(head(group)).map((one) => box(one).right);
    return rows(group).every((row) => cells(row).every((one, i) => near(box(one).right, heads[i]))) && near(heads.at(-1), c.right - 16);
  };
  // 媒体表一行：已储存、占用空间、未下载、无法访问四格的字
  const media = (id) => cells($(`.settings [data-group="媒体"] [data-row="${id}"]`)).map((one) => one.textContent);
  // 假后台照列表里的配图数（fakeStats.ts）：有缩略图的算下好了，没有的算只记了地址；头像照作者
  const fakeMedia = (kind) => {
    if (kind === 'avatar') {
      const people = new Map();
      for (const i of kept().filter((one) => one.author_id)) people.set(i.source + '/' + i.author_id, !!i.avatar || !!people.get(i.source + '/' + i.author_id));
      const stored = [...people.values()].filter(Boolean).length;
      return [stored, people.size - stored];
    }
    const all = kept().flatMap((i) => i.media ?? []).filter((one) => one.kind === kind);
    return [all.filter((one) => one.thumb).length, all.filter((one) => !one.thumb).length];
  };
  const monthVideos = () => {
    const n = now(), start = new Date(n.getFullYear(), n.getMonth(), 1).getTime();
    return kept().filter((i) => Date.parse(i.saved_at) >= start).flatMap((i) => i.media ?? []).filter((one) => one.kind === 'video' && one.thumb).length;
  };
  // 柱子：头一根贴左边、最后一根贴右边（都往里 16），最高的那根顶满，别的照条数比例
  const bars = () => {
    const c = box(card('收藏')), all = days(), counts = dayCounts(), most = Math.max(...counts);
    const full = box($('.settings .stat-bars')).height, h = all.map((d) => box(d.firstElementChild).height);
    return all.length === 30 && near(box(all[0]).left, c.left + 16) && near(box(all.at(-1)).right, c.right - 16)
      && Math.abs(full - T.px('--h-stat-chart')) < 0.6 && h.every((one, i) => Math.abs(one - (most ? (counts[i] / most) * full : 0)) < 0.6);
  };
  const meters = () => {
    const counts = authors().map((row) => num(row.querySelector('.stat-num').textContent));
    const fills = authors().map((row) => box(row.querySelector('.stat-meter > i')).width), full = box(authors()[0].querySelector('.stat-meter')).width;
    return near(full, T.px('--stat-meter-w')) && fills.every((one, i) => Math.abs(one - (counts[i] / counts[0]) * full) < 0.6)
      && counts.every((one, i) => i === 0 || counts[i - 1] >= one);
  };
  const tabular = () => $$('.settings :is(.stat-big, .stat-row:not(.stat-head) .stat-cell, .stat-num)')
    .every((el) => getComputedStyle(el).fontVariantNumeric.includes('tabular-nums'));
  // AI 处理一行：右边的值、下面的小字
  const ai = (row) => $(`.settings [data-group="AI 处理"] [data-row="${row}"] .set-val`)?.textContent ?? '';
  const aiNote = (row) => $(`.settings [data-group="AI 处理"] [data-row="${row}"] .set-desc`)?.textContent ?? null;
  // 知识库：每一行的名字、右边的值、下面的小字
  const knowledge = () => $$('.settings [data-group="知识库"] .set-row').map((row) => [row.dataset.row, row.querySelector('.set-val').textContent,
    row.querySelector('.set-desc')?.textContent ?? null]);
  // 假的本地模型：语义搜索下好、开着，或者没下
  const semantic = (on) => {
    Object.assign(F().local.models.semantic, on ? { state: 'ready', progress: 100, on: true } : { state: 'none', progress: 0, on: false });
    return true;
  };
  // 占用空间：下面那几段的名字和大小、分段条、最下面一行、「重新计算」
  const spaceGroup = () => $('.settings [data-group="占用空间"]');
  const spaceTotal = () => spaceGroup()?.querySelector('.set-store-top .set-val')?.textContent ?? '';
  const space = () => [...(spaceGroup()?.querySelectorAll('.stat-legend li') ?? [])].map((li) => {
    const size = li.querySelector('b').textContent;
    return [li.textContent.replace(size, ''), size];
  });
  const segments = () => [...(spaceGroup()?.querySelectorAll('.set-store-bar > i') ?? [])];
  const spaceWhen = () => spaceGroup()?.querySelector('.stat-again .set-desc')?.textContent ?? null;
  const again = () => spaceGroup()?.querySelector('.stat-again button');
  // 假后台摆的已用空间照小样分六段（和 spaceSlices.ts 同一个分法），量分段条每段的宽窄照大小比例（一段至少占一共的 1%）
  const fakeSpace = () => {
    const s = T.settings(), p = s.storage, m = s.storageMedia;
    return { video: m.video, image: m.image + m.clip + m.avatar, text: p.items - m.video - m.image - m.clip - m.avatar,
      models: p.models + p.runtimes, index: s.storageIndex, rest: p.database + p.cache + p.other - s.storageIndex };
  };
  const spaceBar = () => {
    const sizes = fakeSpace(), shown = segments(), bar = box(spaceGroup().querySelector('.set-store-bar'));
    const total = Object.values(sizes).reduce((a, b) => a + b, 0), grow = shown.map((i) => Math.max(sizes[i.dataset.part], total * 0.01));
    const room = bar.width - 2 * (shown.length - 1), sum = grow.reduce((a, b) => a + b, 0);
    return JSON.stringify(shown.map((i) => i.dataset.part)) === JSON.stringify(Object.keys(sizes).filter((k) => sizes[k] > 0))
      && shown.every((i, n) => Math.abs(box(i).width - (room * grow[n]) / sum) < 1)
      && near(box(shown[0]).left, bar.left) && near(box(shown.at(-1)).right, bar.right);
  };
  // 后台与备份：一行右边的值、值的颜色标记、下面的小字
  const upkeep = (row) => $(`.settings [data-group="后台与备份"] [data-row="${row}"] .set-val`);
  const upkeepNote = (row) => $(`.settings [data-group="后台与备份"] [data-row="${row}"] .set-desc`)?.textContent ?? null;
  const open = () => { T.tab('统计').click(); return true; };
  const away = () => { T.tab('资料库').click(); return true; };
  return { T, F, $, $$, order, box, near, tile, num, kept, now, midnight, since, card, days, dayCounts, rows, head, cells, authors, groups, textLeft,
    columns, media, fakeMedia, monthVideos, ai, aiNote, knowledge, semantic, spaceGroup, spaceTotal, space, segments, spaceWhen, again, fakeSpace, spaceBar,
    upkeep, upkeepNote, bars, meters, tabular, open, away };
})();
JS
)" >/dev/null
}
open_shell "?sources=all"
stats_helpers
W=window.__st
T=window.__set

ab eval "$T.\$('[data-foot=settings]').click()" >/dev/null
check "设置侧栏「沉淀」那一组最后是「统计」（防：统计藏在别的组里找不到）" "$T.navGroups()[1][0] === '沉淀' && $T.navGroups()[1][1].at(-1) === '统计'"
ab eval "$T.search('今年')" >/dev/null
expect "搜设置「今年」：找到统计" "JSON.stringify($T.\$\$('.set-nav [data-tab]').map((r) => r.dataset.tab)) === '[\"统计\"]'"
ab eval "$T.search(''); $W.open()" >/dev/null
expect "到「统计」：收藏、来源、整理、收藏最多的作者、媒体、AI 处理、知识库、占用空间、后台与备份九组，读到了" \
  "$T.title() === '统计' && JSON.stringify($W.groups()) === '[\"收藏\",\"来源\",\"整理\",\"作者\",\"媒体\",\"AI 处理\",\"知识库\",\"占用空间\",\"后台与备份\"]'
    && $W.tile('收藏', '全部') !== '—'"

# —— 数对得上
check "收藏：全部、今年、本月、本周（周一起）、今天和存着的对得上，不算废纸篓里的（防：数错一段、把删掉的也算上）" \
  "(() => { const n = $W.now(), y = new Date(n.getFullYear(), 0, 1).getTime(), m = new Date(n.getFullYear(), n.getMonth(), 1).getTime(); \
  return $W.num($W.tile('收藏', '全部')) === $W.kept().length && $W.num($W.tile('收藏', '今年')) === $W.since(y) && $W.num($W.tile('收藏', '本月')) === $W.since(m) \
  && $W.num($W.tile('收藏', '本周')) === $W.since($W.midnight((n.getDay() + 6) % 7)) && $W.num($W.tile('收藏', '今天')) === $W.since($W.midnight(0)); })()"
check "最近 30 天：30 根，一共几条和存着的对得上，最后一根写「今天」，右上写一共几条、日均几条（防：柱子少一天、错一天）" \
  "(() => { const total = $W.dayCounts().reduce((a, b) => a + b, 0); return $W.days().length === 30 && total === $W.since($W.midnight(29)) \
  && $W.days().at(-1).dataset.tip.startsWith('今天') \
  && $W.\$('.settings [data-row=\"最近 30 天\"] .set-val').textContent === \`\${total} 条，日均 \${Math.round(total / 30)} 条\`; })()"
# 没过时印出侧栏的顺序、表里每一行（来源、表上写的数、存着的数）、存着的有哪几个来源（云端检查第 02 张：云端上没过，只印 false 看不出是哪一半）
check "来源：每个来源的「全部」和存着的对得上，照侧栏来源的顺序列，没收过的来源不列（防：表里的顺序和侧栏对不上、列出一排 0）" \
  "(() => { const order = $W.order; const ids = $W.rows().map((r) => r.dataset.row); \
  const by = (id) => $W.kept().filter((item) => item.source === id).length; \
  const kept = [...new Set($W.kept().map((item) => item.source))]; \
  const ok = order.length > 1 && ids.length === kept.length \
  && ids.every((id, i) => i === 0 || order.indexOf(ids[i - 1]) < order.indexOf(id)) \
  && $W.rows().every((r) => $W.num($W.cells(r).at(-1).textContent) === by(r.dataset.row)); \
  return ok || JSON.stringify({ order, kept, rows: $W.rows().map((r) => [r.dataset.row, $W.cells(r).at(-1).textContent, by(r.dataset.row)]) }); })()"
check "整理：未读、标星、尚未归类、废纸篓、分类、作者和存着的对得上（防：废纸篓里的算进未读、作者数成条数）" \
  "(() => { const k = $W.kept(), F = $W.F(); return $W.num($W.tile('整理', '未读')) === k.filter((i) => !i.read).length \
  && $W.num($W.tile('整理', '标星')) === k.filter((i) => i.starred).length \
  && $W.num($W.tile('整理', '尚未归类')) === k.filter((i) => !(i.categories ?? []).length).length \
  && $W.num($W.tile('整理', '废纸篓')) === F.items.length - k.length && $W.num($W.tile('整理', '分类')) === F.categories.length \
  && $W.num($W.tile('整理', '作者')) === new Set(k.filter((i) => i.author_id).map((i) => i.source + '/' + i.author_id)).size; })()"
check "收藏最多的作者：最多 5 位，多的在前，细条照第一位顶满、别的照比例（防：排反、细条长短和数对不上）" "$W.authors().length === 5 && $W.meters()"
check "媒体：图片、动图、视频、头像照这个顺序，已储存、未下载和存着的对得上，没下成的是 0（防：少一行、几种的数串了行）" \
  "JSON.stringify($W.rows('媒体').map((r) => r.dataset.row)) === '[\"image\",\"clip\",\"video\",\"avatar\"]' \
  && JSON.stringify($W.rows('媒体').map((r) => r.querySelector('.stat-name').textContent)) === '[\"图片\",\"动图\",\"视频\",\"头像\"]' \
  && ['image', 'clip', 'video', 'avatar'].every((k) => { const [stored, remote] = $W.fakeMedia(k), m = $W.media(k); \
  return $W.num(m[0]) === stored && $W.num(m[2]) === remote && m[3] === '0'; }) && $W.fakeMedia('image')[0] > 0"
check "媒体：占用空间照已用空间里各种媒体占的写（防：写成收藏一共占的、几种串了行）" \
  "JSON.stringify(['image', 'clip', 'video', 'avatar'].map((k) => $W.media(k)[1])) === '[\"650 MB\",\"42 MB\",\"944 MB\",\"3.1 MB\"]'"
check "本月下载的视频：本月存的、下好了的视频几个（防：数成全部视频，或者数成条数）" \
  "$W.\$('.settings [data-row=\"本月视频\"] .set-val').textContent === \`\${$W.monthVideos()} 个\`"
check "AI 处理：视频转写几个、总时长（照分钟四舍五入）、等待转写和转写失败几个，校对几个、翻译几条（防：时长写成秒数、几行的数串了）" \
  "$W.ai('视频转写') === '12 个' && $W.aiNote('视频转写') === '总时长 3 小时 51 分钟，2 个等待转写，1 个转写失败' \
  && $W.ai('校对') === '9 个' && $W.ai('翻译') === '41 条'"
check "语义搜索没开：写「未打开」、说去哪打开（防：写成 0 条，像是开着却一条都没建）" \
  "$W.ai('语义搜索索引') === '未打开' && $W.aiNote('语义搜索索引') === '在「AI 功能」中为语义搜索选择模型后开始建立'"
check "知识库：几个主题分在几个主干下、几个条目从几条收藏里拆出、几项待归类，向 AI 提问几次、大约多少字，费用写到美分（防：几行的数串了、小字里一长串数）" \
  "JSON.stringify($W.knowledge()) === JSON.stringify([['主题', '57 个', '分在 4 个主干下'], ['条目', '320 个', '从 86 条收藏中拆出'], ['待归类', '3 项', null],
    ['向 AI 提问', '1,312 次', '最近 30 天 56 次。共发送约 120 万字，收到约 18 万字'], ['费用', '\$1.23', '仅统计接口报告的费用，使用订阅的不计']])"
check "占用空间：资料库一共多大、磁盘还剩多少；六段照小样的顺序，图片含动图和头像、数据库和其他扣掉语义索引，本地模型没下写未下载（防：一块算两遍、和资料库页对不上）" \
  "$W.spaceTotal() === '2.1 GB，磁盘剩余 408 GB' && JSON.stringify($W.space()) === JSON.stringify([['视频', '944 MB'], ['图片', '695 MB'], ['正文', '101 MB'], \
  ['本地模型和运行环境', '未下载'], ['语义搜索索引', '55 MB'], ['数据库和其他', '262 MB']])"
check "后台与备份：后台开了多久（照分钟往下取整）、最近 30 天自动重启几次；插件几分钟内来过写已连接、小字写多久前保存过；没设置备份写尚未设置、说去哪加（防：开了多久写成秒数、没备份过写成备份成功）" \
  "$W.upkeep('后台运行时间').textContent === '3 天 4 小时' && $W.upkeepNote('后台运行时间') === '最近 30 天自动重启 1 次' \
  && $W.upkeep('浏览器插件').textContent === '已连接' && $W.upkeepNote('浏览器插件') === '18分钟前保存过内容' \
  && $W.upkeep('上次备份').textContent === '尚未设置' && $W.upkeepNote('上次备份') === '在「备份」中添加备份位置后开始备份'"
check "分段条：没下的本地模型不画，别的五段宽窄照大小比例，从条的左头排到右头（防：0 的也画出一截、长短和大小对不上）" "$W.spaceBar()"
check "占用空间最下面一行：左边写多久前算的，右边「重新计算」能点（防：看不出是什么时候算的）" \
  "/^(刚刚|\\d+分钟前)计算$/.test($W.spaceWhen()) && $W.again().textContent === '重新计算' && !$W.again().disabled && !$W.again().getAttribute('aria-busy')"

# —— 量画出来的
check "数字都是等宽数字（防：上下两行的 1 和 8 宽窄不一，一列对不齐）" "$W.tabular()"
check "表：每一列表头和数字右边对齐，最右一列贴着卡片右边往里 16，来源、媒体两张表都是（防：表头和数字错开、数字贴着卡片边）" \
  "$W.columns() && $W.columns('媒体')"
check "AI 处理每行右边的数和上面媒体表最右一列右边对齐（防：上下两块的数错开几个像素）" \
  "$W.\$\$('.settings [data-group=\"AI 处理\"] .set-val').every((v) => $W.near($W.box(v).right, $W.box($W.cells($W.head('媒体')).at(-1)).right))"
check "知识库每行：右边的数和上面 AI 处理的右边对齐，名字、小字离卡片左边 16（防：上下两块错开几个像素）" \
  "(() => { const c = $W.box($W.card('知识库')), right = $W.box($W.\$('.settings [data-group=\"AI 处理\"] .set-val')).right;
    return $W.\$\$('.settings [data-group=\"知识库\"] .set-val').every((v) => $W.near($W.box(v).right, right))
      && $W.\$\$('.settings [data-group=\"知识库\"] :is(.set-label, .set-desc)').every((t) => $W.near($W.textLeft(t), c.left + 16)); })()"
check "媒体表的名字没有图标，和卡片左边隔 16，和下面「本月下载的视频」从同一条线开始（防：名字前面空出图标的位置、上下错开）" \
  "$W.near($W.textLeft($W.rows('媒体')[0].querySelector('.stat-name')), $W.box($W.card('媒体')).left + 16) \
  && $W.near($W.textLeft($W.rows('媒体')[0].querySelector('.stat-name')), $W.textLeft($W.\$('.settings [data-row=\"本月视频\"] .set-label')))"
check "占用空间：「资料库」、分段条、第一列的名字、最下面的小字左边都离卡片 16，分段条和「重新计算」右边离卡片 16，名字三个一行、两行一列一列对齐（防：几样错开几个像素）" \
  "(() => { const c = $W.box($W.card('占用空间')), g = $W.spaceGroup(), li = [...g.querySelectorAll('.stat-legend li')]; \
  const bar = $W.box(g.querySelector('.set-store-bar')), lefts = [g.querySelector('.set-label'), li[0], li[3], g.querySelector('.stat-again .set-desc')]; \
  return li.length === 6 && lefts.every((el) => $W.near($W.box(el).left, c.left + 16)) \
  && $W.near(bar.left, c.left + 16) && $W.near(bar.right, c.right - 16) && $W.near($W.box($W.again()).right, c.right - 16) \
  && [0, 1, 2].every((n) => $W.near($W.box(li[n]).left, $W.box(li[n + 3]).left) && $W.near($W.box(li[n]).top, $W.box(li[0]).top)) \
  && $W.box(li[1]).left > $W.box(li[0]).left + 100; })()"
check "占用空间最下面一行：小字和「重新计算」上下居中对齐（防：小字比按钮高一截）" \
  "(() => { const d = $W.box($W.spaceGroup().querySelector('.stat-again .set-desc')), b = $W.box($W.again()); \
  return Math.abs((d.top + d.bottom) / 2 - (b.top + b.bottom) / 2) < 1; })()"
ab set viewport 640 900 >/dev/null
expect "窗口窄了：占用空间下面两个一行，名字和大小都在一行里、不伸到卡片外（防：「本地模型和运行环境」「未下载」各折成两行）" \
  "(() => { const c = $W.box($W.card('占用空间')), li = [...$W.spaceGroup().querySelectorAll('.stat-legend li')], one = $W.box(li[0]).height;
    return li.length === 6 && li.every((el, n) => $W.near($W.box(el).height, one) && $W.near($W.box(el).left, $W.box(li[n % 2]).left)
        && $W.box(el.lastElementChild).right <= c.right - 16)
      && $W.box(li[1]).left > $W.box(li[0]).left + 100 && $W.box(li[2]).top > $W.box(li[0]).top; })()"
ab set viewport 1440 900 >/dev/null
check "后台与备份：名字、小字离卡片左边 16，右边的值离卡片右边 16、和上面 AI 处理的数右边对齐（防：上下几块的数错开几个像素）" \
  "(() => { const c = $W.box($W.card('后台与备份')), right = $W.box($W.\$('.settings [data-group=\"AI 处理\"] .set-val')).right; \
  return ['后台运行时间', '浏览器插件', '上次备份'].every((row) => $W.near($W.box($W.upkeep(row)).right, c.right - 16) && $W.near($W.box($W.upkeep(row)).right, right) \
  && $W.near($W.box($W.upkeep(row).closest('.set-row').querySelector('.set-label')).left, c.left + 16)); })()"
check "柱子：头一根、最后一根往里 16，最高那天顶满 112，别的照条数比例（防：柱子高矮和条数对不上）" "$W.bars()"
check "名字从同一条线开始：来源名和作者名左边对齐，图标和头像也左边对齐（防：上下两组的名字错开几个像素）" \
  "$W.near($W.textLeft($W.rows()[0].querySelector('.stat-name')), $W.textLeft($W.authors()[0].querySelector('.set-label'))) \
  && $W.near($W.box($W.rows()[0].querySelector('.icon')).left, $W.box($W.authors()[0].querySelector('.avatar')).left)"
check "大数字一排：每格的小字和大数字左边对齐，第一格和卡片左边隔 16（防：数字和上面的小字错开）" \
  "$W.\$\$('.settings .stat-tile').every((t) => $W.near($W.textLeft(t.querySelector('.set-desc')), $W.textLeft(t.querySelector('.stat-big')))) \
  && $W.near($W.textLeft($W.\$('.settings .stat-tile .set-desc')), $W.box($W.card('收藏')).left + 16)"
check "每个分组块里第一行、最后一行的字离块边至少 12（防：表头、大数字贴着卡片边）" "$T.tight().length === 0"
ab eval "$W.days().at(-1).dispatchEvent(new MouseEvent('mouseover', { bubbles: true }))" >/dev/null
check "鼠标停在柱子上写哪天几条（防：光看柱子看不出是哪天）" "/^今天　\\d+ 条$/.test($W.days().at(-1).dataset.tip)"

# —— 新存的、删掉的，回来再看跟上
before=$(ab eval "$W.num($W.tile('收藏', '全部'))")
ab eval "$W.F().add({ authorHandle: 'stats_new', lead: '统计页检查新存的一条' }); $W.away()" >/dev/null
ab eval "$W.open()" >/dev/null
expect "新存了一条，回到统计：全部多一条，今天是 1（假后台的现在跟到新存的那一刻）（防：开着窗口新存的不算进去）" \
  "$W.num($W.tile('收藏', '全部')) === $before + 1 && $W.tile('收藏', '今天') === '1' && $W.dayCounts().at(-1) === 1"
ab eval "$W.away(); const F = $W.F(); F.items = F.items.map((item) => (item.author_handle === 'stats_new' ? { ...item, trashed: true } : item))" >/dev/null
ab eval "$W.open()" >/dev/null
expect "把它放进废纸篓，回到统计：全部少一条，废纸篓多一条（防：删掉的还算在收藏里）" \
  "$W.num($W.tile('收藏', '全部')) === $before && $W.num($W.tile('整理', '废纸篓')) === $W.F().items.length - $W.kept().length"

# —— AI 处理：语义搜索打开以后写建好几条、还差几条；等待、失败都是 0 时小字只写总时长
ab eval "$W.away(); $W.semantic(true); Object.assign($W.F().statsAI, { waiting: 0, failed: 0 })" >/dev/null
ab eval "$W.open()" >/dev/null
expect "语义搜索开着：写建好几条，小字写一共几条、几条尚未建立索引（一共是没在废纸篓里的条数）（防：开了还写未打开、算上废纸篓）" \
  "$W.ai('语义搜索索引') === \`\${$W.kept().length - 5} 条\` && $W.aiNote('语义搜索索引') === \`共 \${$W.kept().length} 条，5 条尚未建立索引\`"
check "等待转写、转写失败都是 0：小字只写总时长（防：写一串「0 个等待转写，0 个转写失败」）" "$W.aiNote('视频转写') === '总时长 3 小时 51 分钟'"
ab eval "$W.away(); Object.assign($W.F().statsAI, { transcribed: 0, seconds: 0, unindexed: 0 })" >/dev/null
ab eval "$W.open()" >/dev/null
expect "一个视频都没转、索引都建好了：视频转写没有小字、行变矮，索引写都已建立（防：写「总时长 不到 1 分钟」、写「0 条尚未建立索引」）" \
  "$W.ai('视频转写') === '0 个' && $W.aiNote('视频转写') === null && $W.aiNote('语义搜索索引') === \`共 \${$W.kept().length} 条，都已建立索引\`"
check "AI 处理改了几回以后，每个分组块里的字离块边还是至少 12（防：没小字的那一行贴着卡片边）" "$T.tight().length === 0"

# —— 知识库：刚开始拆，接口没报过花了多少；一次都没拆过
ab eval "$W.away(); $W.F().statsKnowledge = { topics: 0, trunks: 0, entries: 0, items: 0, waiting: 2, asks: 1, recent_asks: 1, sent: 3249, got: 40 }" >/dev/null
ab eval "$W.open()" >/dev/null
expect "主题、条目都还没有：不写「分在 0 个主干下」「从 0 条收藏中拆出」；接口没报过花了多少：没有「费用」（防：写成 \$0.00，像是没花钱）" \
  "JSON.stringify($W.knowledge()) === JSON.stringify([['主题', '0 个', null], ['条目', '0 个', null], ['待归类', '2 项', null],
    ['向 AI 提问', '1 次', '最近 30 天 1 次。共发送约 3,200 字，收到不到 100 字']])"
check "知识库改了几回以后，每个分组块里的字离块边还是至少 12（防：没小字的那几行贴着卡片边）" "$T.tight().length === 0"
ab eval "$W.away(); $W.F().statsKnowledge = null" >/dev/null
ab eval "$W.open()" >/dev/null
expect "一次都没拆过：没有「知识库」这一组，别的照旧（防：列出一排 0）" \
  "$W.ai('校对') === '9 个' && !$W.groups().includes('知识库') && $W.groups().length === 8"

# —— 占用空间：点「重新计算」叫后台重数；大的资料库数得慢，按钮转着、先画上回的，数完自己换上
ab eval "Object.assign($T.settings(), { storageSlow: true, storageRecounts: 0 }); $W.again().click()" >/dev/null
expect "点了「重新计算」：后台重数一回；数得慢时按钮转着、小字写上回的结果正在重新计算，分段照上回的画着（防：点了没反应、一点就把分段条清空）" \
  "$T.settings().storageRecounts === 1 && $W.again().getAttribute('aria-busy') === 'true' && /的结果，正在重新计算$/.test($W.spaceWhen()) && $W.space().length === 6"
ab eval "$T.settings().storage.database += 100e6; Object.assign($T.settings(), { storageSlow: false }); \
  $T.settings().storageCount = { measuring: false, measuredAt: new Date().toISOString() }" >/dev/null
expect "数完了：不用离开统计页，数据库和其他换成新的，小字写刚刚计算，按钮不转了（正在数时隔两秒再要一回）（防：得换一页再回来才看得到）" \
  "$W.space()[5][1] === '362 MB' && $W.spaceWhen() === '刚刚计算' && !$W.again().getAttribute('aria-busy')"
ab eval "$W.again().click()" >/dev/null
expect "数得快的：点了马上是新的，小字还是刚刚计算（防：刚数过 30 秒以内点了不重数）" "$T.settings().storageRecounts === 2 && $W.spaceWhen() === '刚刚计算'"
ab eval "$W.away(); $T.settings().storageIndex = null; $T.settings().storageCount.measuring = true" >/dev/null
ab eval "$W.open()" >/dev/null
expect "升级前数的、还没单独数语义索引：一共多大照写，分段条不画、名字不列，等重数完（防：把没分开的整块画成正文）" \
  "$W.spaceTotal().startsWith('2.2 GB，磁盘剩余') && $W.segments().length === 0 && $W.space().length === 0 && /的结果，正在重新计算$/.test($W.spaceWhen())"
ab eval "$T.settings().storageIndex = 52 * 1024 * 1024; $T.settings().storageCount = { measuring: false, measuredAt: new Date().toISOString() }" >/dev/null
expect "重数完：分段条和名字自己出来" "$W.space().length === 6 && $W.segments().length === 5"
check "占用空间改了几回以后，每个分组块里的字离块边还是至少 12（防：最下面一行贴着卡片边）" "$T.tight().length === 0"

# —— 后台与备份：没重启过、插件没来过、备份有没成的
ab eval "$W.away(); Object.assign($W.F().statsService, { restarts: 0 }); Object.assign($T.settings().plugin, { seenAt: null, savedAt: null }); \
  const at = (hours) => new Date(Date.now() - hours * 3600e3).toISOString(); \
  Object.assign($W.F().backup, { password: true, destinations: [ \
    { id: 'd1', kind: 'folder', name: 'T7', location: '/Volumes/T7/himind备份', reachable: true, \
      last_at: at(3), last_result: 'failed', last_message: '磁盘已满', stale: true }, \
    { id: 'd2', kind: 'folder', name: 'NAS', location: '/Volumes/NAS/himind备份', reachable: true, \
      last_at: at(5), last_result: 'ok', last_ok_at: at(5) } ] })" >/dev/null
ab eval "$W.open()" >/dev/null
expect "没重启过写没有自动重启；插件从没来过写从未连接、说去哪看；备份有一个没成：右边写多久前备份失败、标红，小字写几个里几个失败、好久没成的标黄（防：没成的还说备份成功、写「0 次」）" \
  "$W.upkeepNote('后台运行时间') === '最近 30 天没有自动重启' && $W.upkeep('浏览器插件').textContent === '从未连接' \
  && $W.upkeepNote('浏览器插件') === '在「收集」中查看安装方法' && $W.upkeep('上次备份').textContent === '3小时前，备份失败' \
  && $W.upkeep('上次备份').dataset.tone === 'error' && $W.upkeepNote('上次备份') === '2 个备份位置，1 个备份失败，1 个已 3 天未成功备份' \
  && getComputedStyle($W.upkeep('上次备份')).color !== getComputedStyle($W.upkeep('后台运行时间')).color \
  && $W.\$('.settings [data-group=\"后台与备份\"] [data-row=\"上次备份\"] .set-desc [data-tone=warn]') !== null"
check "后台与备份改了几回以后，每个分组块里的字离块边还是至少 12" "$T.tight().length === 0"

# —— 媒体占多大：已用空间还没数完写「—」，数完自己换上；升级前数的没分开数媒体，也写「—」
ab eval "$W.away(); Object.assign($T.settings().storageCount, { measuring: true, measuredAt: null })" >/dev/null
ab eval "$W.open()" >/dev/null
expect "已用空间一回都没数过、正在数：媒体占用空间那一列写「—」，个数照写；占用空间写正在计算、分段条空着、按钮转着（防：写成 0 KB，当成真的没占空间）" \
  "['image', 'clip', 'video', 'avatar'].every((k) => $W.media(k)[1] === '—' && $W.media(k)[0] !== '—') \
  && $W.spaceTotal() === '正在计算' && $W.segments().length === 0 && $W.space().length === 0 && $W.spaceWhen() === '' \
  && $W.again().getAttribute('aria-busy') === 'true'"
ab eval "Object.assign($T.settings().storageMedia, { image: 9.4e9, clip: 8e8, video: 12.6e9, avatar: 12e6 }); \
  Object.assign($T.settings().storageCount, { measuring: false, measuredAt: new Date().toISOString() })" >/dev/null
expect "数完了：不用离开统计页，占用空间那一列自己换上（正在数时隔两秒再要一回）（防：得换一页再回来才看得到）" \
  "JSON.stringify(['image', 'clip', 'video', 'avatar'].map((k) => $W.media(k)[1])) === '[\"9.4 GB\",\"800 MB\",\"13 GB\",\"12 MB\"]'"
ab eval "$W.away(); $T.settings().storageMedia = {}" >/dev/null
ab eval "$W.open()" >/dev/null
expect "升级前数的已用空间没分开数媒体：占用空间写「—」，等重数完（防：写成 0 KB）" "['image', 'clip', 'video', 'avatar'].every((k) => $W.media(k)[1] === '—')"

# —— 还没读到：写「—」，不画半截；后台回来接着读
open_shell "?sources=all"
stats_helpers
ab eval "$W.F().setOnline(false); $T.\$('[data-foot=settings]').click()" >/dev/null
ab eval "$W.open()" >/dev/null
expect "后台没连上时头一次打开统计：数字都写「—」，最近 30 天写无法连接后台，没有来源、作者两组（防：写出一排 0 当成真的没收过）" \
  "$W.\$\$('.settings .stat-big').length === 11 && $W.\$\$('.settings .stat-big').every((el) => el.textContent === '—') && $W.days().length === 0 \
  && $W.\$('.settings [data-row=\"最近 30 天\"] .set-val').textContent === '无法连接后台' \
  && JSON.stringify($W.groups()) === '[\"收藏\",\"整理\",\"媒体\",\"AI 处理\",\"占用空间\",\"后台与备份\"]' \
  && ['视频转写', '校对', '翻译', '语义搜索索引'].every((row) => $W.ai(row) === '—' && $W.aiNote(row) === null) \
  && $W.spaceTotal() === '无法连接后台' && $W.segments().length === 0 && $W.again().disabled \
  && ['后台运行时间', '浏览器插件', '上次备份'].every((row) => $W.upkeep(row).textContent === '—' && $W.upkeepNote(row) === null) \
  && ['image', 'clip', 'video', 'avatar'].every((k) => $W.media(k).every((one) => one === '—')) \
  && $W.\$('.settings [data-row=\"本月视频\"] .set-val').textContent === '—'"
ab eval "$W.F().setOnline(true)" >/dev/null
expect "后台连上了：自己读一回，数字都写上（防：得关掉设置再开才看得到）" "$W.num($W.tile('收藏', '全部')) === $W.kept().length && $W.days().length === 30"

# —— 一条都没有
open_shell "?empty"
stats_helpers
ab eval "$T.\$('[data-foot=settings]').click()" >/dev/null
ab eval "$W.open()" >/dev/null
expect "一条都没有：数字都是 0，30 根柱子都是平的，没有来源、作者两组，媒体都是 0 个（防：新资料库画出满格的柱子、列出空表）" \
  "$W.\$\$('.settings .stat-big').length === 11 && $W.\$\$('.settings .stat-big').every((el) => el.textContent === '0') && $W.days().length === 30 \
  && $W.days().every((d) => $W.box(d.firstElementChild).height === 0) && JSON.stringify($W.groups()) === '[\"收藏\",\"整理\",\"媒体\",\"AI 处理\",\"占用空间\",\"后台与备份\"]' \
  && ['image', 'clip', 'video', 'avatar'].every((k) => { const m = $W.media(k); return m[0] === '0' && m[2] === '0' && m[3] === '0'; }) \
  && $W.\$('.settings [data-row=\"本月视频\"] .set-val').textContent === '0 个'"
