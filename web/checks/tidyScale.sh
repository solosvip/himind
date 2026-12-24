# 网页检查：设置「整理备份」里 5000 处差异，打开、滚动、全选、定怎么处理、到确认各要多久（备份整理第 04 张）。
# 量的是速度，和 listScale.sh、knowledgeScale.sh 一起由「网页规模」那一台单独跑；样子和点一遍在 tidy.sh。
# 本机量的 2026-12-05：打开 37 毫秒、滚动最慢一帧 19、全选 34、定删除 32。
# 原来一下画全 5000 行，2000 行打开就要 2 秒、5000 行卡死，换成长列表只画看得见的几十行。上限给检查机留了余量。
# 滚动看 95% 的帧（和 listScale.sh 的快速滚动一样）：只看最慢的一帧，偶尔顿一下就算没过（待定第 205 张）；帧帧都慢照样拦。
# 原来在 tidy.sh 里，和几个浏览器挤在一台上，碰上整段都忙还是会冤枉（待定第 241 张），挪过来了，上限没放宽
session="$session-tidy" # 另开一个浏览器：上一串收尾时把它那个关了
ab set viewport 1440 900 >/dev/null
open_tidy_page
ab eval "$T.\$('[data-foot=settings]').click()" >/dev/null
expect "打开设置" "!!$T.tab('备份')"
ab eval "$T.tab('备份').click()" >/dev/null
expect "备份页有「整理备份」那一行（检查自己的准备）" "!!$W.backupRow('整理备份')"
ab eval "$D.items = $W.make(5000); window.__tdScale = null; (async () => { try {
  const frame = () => new Promise((done) => requestAnimationFrame(done));
  const t0 = performance.now();
  $W.backupRow('整理备份').querySelector('button').click();
  while (!($W.sheet() && $W.kinds()[0] === '仅在备份5000' && $W.rows().length >= 10) && performance.now() - t0 < 20000) await frame();
  await frame();
  const open = performance.now() - t0;
  const list = $W.\$('.tidy-stage > .tidy-list', $W.sheet());
  let last = performance.now();
  const dts = [];
  for (let i = 0; i < 60; i++) { list.scrollTop += 600; await frame(); const now = performance.now(); dts.push(now - last); last = now; }
  dts.sort((a, b) => a - b);
  const t1 = performance.now();
  $W.all().click();
  while ($W.all().getAttribute('aria-checked') !== 'true' && performance.now() - t1 < 20000) await frame();
  await frame();
  const all = performance.now() - t1;
  const t2 = performance.now();
  $W.act('从备份删除').click();
  while (!$W.bar().startsWith('已跳过') && performance.now() - t2 < 20000) await frame();
  await frame();
  const decide = performance.now() - t2;
  const t3 = performance.now();
  $W.button('下一步').click();
  while (!($W.run('从备份删除') && $W.rows().length >= 5) && performance.now() - t3 < 20000) await frame();
  await frame();
  window.__tdScale = JSON.stringify({ open: Math.round(open),
    scroll: Math.round(dts[Math.floor(dts.length * 0.95)]), worst: Math.round(dts.at(-1)),
    all: Math.round(all), decide: Math.round(decide), next: Math.round(performance.now() - t3) });
} catch (e) { window.__tdScale = JSON.stringify({ error: e.message }); } })(); true" >/dev/null
expect "量完 5000 处" "window.__tdScale !== null"
print -r -- "  量到的：$(ab eval 'window.__tdScale')" # 过了也印：下回变慢，翻前几回的记录比
check "5000 处差异：打开 1 秒内、滚动 95% 的帧 0.1 秒内、全选和定从备份删除 0.3 秒内、到确认 0.5 秒内（防：差异一多就卡住）" \
  "(() => { const m = JSON.parse(window.__tdScale); return m.open < 1000 && m.scroll < 100 && m.all < 300 && m.decide < 300 && m.next < 500; })()"
no_page_errors "整理备份 5000 处"
ab close >/dev/null 2>&1 || true
