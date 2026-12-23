// 视频浮在顶上：竖屏视频一打开时播放区最高到看得见的高度减 --vd-title-room（标题、作者一打开就看得到）；视频详情往下滚时，播放区停在工具栏下面不走（好边看文字稿边点着跳）：滚多少缩多少，最矮是看得见的高度的一半；宽高按视频的比例一起缩、居中，
// 两边露出纸（详情直接写在纸上），不垫深色；缩的时候标题紧跟着它的下沿，缩到最小以后文字稿从它底下滚过去——钻进去的字看不见、点不到，也不从工具栏底下露出来。
// 抖音竖屏（文字稿是全的那条）、横屏、真拖进来的竖屏视频都这样，分栏和铺满一样。作者那一行钻到停住的视频底下时，工具栏上就写出作者
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const TB = t.px('--toolbar-h', SH.win), TOP = TB + t.px('--list-top') + t.px('--card-plate');   // 停住时播放区的上沿：和一打开时一样离白块顶（工具栏盖在白块里时再加它的高）一条，和左边封面网格第一排对齐
  const sc = () => $('.detail-scroll'), last = s => $$(`.detail-box ${s}`).pop();   // 换条时新旧两份详情会叠着过渡一下，取新的那份
  const low = () => (sc().clientHeight - TB) / 2;   // 最矮：看得见的高度（滚动区去掉工具栏）的一半
  const top = el => el.getBoundingClientRect().top - sc().getBoundingClientRect().top;
  const under = (x, y) => document.elementsFromPoint(x, y).find(e => sc().contains(e));   // 这一点上露出来的是滚动区里的哪样东西（不算浮在上面的工具栏）
  const full = async on => { if ((t.detail() === 'full') !== on) { SH.toggleFull(); await w(900); } };

  // 从头滚到底，每停一下量播放区：上沿一直在工具栏下面；高 = 原来的高减去滚过的距离，最矮半个窗口；宽按比例跟着缩、居中；缩的时候标题紧跟着它的下沿
  async function walk(r) {
    const bad = [], seen = [], m = t.px('margin-top', last('.vd-title'));
    for (const want of [0, 150, 400, 800, 1600, 1e5]) {
      sc().scrollTop = want; await w(200);
      const s = Math.round(sc().scrollTop), pl = last('.vd-player'), p = pl.getBoundingClientRect(), col = t.inner(last('.vd'));
      const big = Math.min(col.w / r, 2 * low() - t.px('--vd-title-room')), h = Math.max(Math.min(big, low()), big - s), gap = top(last('.vd-title')) - (top(pl) + p.height), mid = p.left + p.width / 2 - (col.x + col.w / 2);
      seen.push(`滚 ${s}：${Math.round(p.width)}×${Math.round(p.height)}`);
      if (Math.abs(top(pl) - TOP) > 1) bad.push(`滚 ${s} 时上沿在 ${Math.round(top(pl))}，应该 ${TOP}`);
      if (Math.abs(p.height - h) > 1) bad.push(`滚 ${s} 时高 ${Math.round(p.height)}，应该 ${Math.round(h)}`);
      if (Math.abs(p.width - p.height * r) > 1) bad.push(`滚 ${s} 时 ${Math.round(p.width)}×${Math.round(p.height)} 不是视频的比例`);
      if (Math.abs(mid) > 1) bad.push(`滚 ${s} 时偏离中线 ${mid.toFixed(1)}`);
      if (big - s > low() && Math.abs(gap - m) > 1) bad.push(`滚 ${s} 时标题离它下沿 ${Math.round(gap)}，应该 ${m}`);
    }
    return bad.length ? [...bad, seen.join('，')] : [];
  }

  // 滚到底以后：缩小的播放区两边是停住那层垫的纸面（和内容板同一份）；钻到它底下（连同工具栏那一条）的字看不见、点不到；露在它下面的照常点得到
  function covered(where) {
    const pl = last('.vd-player'), p = pl.getBoundingClientRect(), sr = sc().getBoundingClientRect(), col = t.inner(last('.vd'));
    const stage = last('.vd-stage') || pl, s = stage.getBoundingClientRect();   // 没有停住的那一层（比如改回了原来的样子）时拿播放区顶上，下面几条照样报错，检查不半路停掉
    const side = under(p.left - 6, p.top + p.height / 2), onPaper = getComputedStyle(stage).backgroundImage === getComputedStyle($('.stage')).backgroundImage;   // 垫的是和内容板同一份纸面
    t.ok(p.width < col.w - 12 && side === stage && onPaper, `${where}：缩小后两边露出的是纸，不是深色的播放区，也不是底下的字`,
      { 播放区宽: Math.round(p.width), 这一栏: col.w, 两边是: side && (side.className || side.tagName), 纸色: onPaper });
    const x = col.x + 20, lines = $$('.detail-box .vd-line').filter(l => sc().contains(l)).map(l => ({ l, r: l.getBoundingClientRect() }));
    const inside = lines.filter(({ r }) => r.top >= sr.top && r.bottom <= s.bottom), shown = lines.filter(({ r }) => r.top >= s.bottom + t.px('--sp-16') && r.bottom <= sr.bottom);
    const peek = inside.filter(({ l, r }) => { const e = under(x, r.top + r.height / 2); return e && l.contains(e); }).map(({ l }) => l.textContent.slice(0, 10));
    const blocked = shown.filter(({ l, r }) => { const e = document.elementFromPoint(x, r.top + r.height / 2); return !e || !l.contains(e); }).map(({ l }) => l.textContent.slice(0, 10));
    t.ok(inside.length >= 3 && !peek.length, `${where}：钻到播放区底下、工具栏底下的文字稿看不见、点不到`, { 钻进去的: inside.length, 露出来的: peek });
    t.ok(shown.length >= 3 && !blocked.length, `${where}：露在播放区下面的文字稿照常看得见、点得到`, { 露在下面的: shown.length, 点不到的: blocked });
    const edge = $('.detail-inner > .edge');
    t.ok(getComputedStyle(edge).display === 'none' || edge.getBoundingClientRect().bottom <= p.top, `${where}：工具栏底下那层渐隐不蒙在视频的上沿`, [getComputedStyle(edge).display, Math.round(edge.getBoundingClientRect().bottom), Math.round(p.top)]);
  }

  // 工具栏上的作者：作者那一行看不见了（钻到停住的视频底下，或滚过工具栏）就淡入，露出来就藏起来——一点点往下滚、再滚回来，每一步都对得上
  async function author() {
    const tb = $('.tb-detail'), bad = [], down = [...Array(101).keys()].map(n => n * 10);
    for (const want of [...down, ...[...down].reverse()]) {
      sc().scrollTop = want; await w(60);
      const hd = last('[data-author-head]').getBoundingClientRect(), line = Math.max((last('.vd-stage') || last('.vd-player')).getBoundingClientRect().bottom, sc().getBoundingClientRect().top + TB);
      if (Math.abs(hd.bottom - line) < 1) continue;   // 正好压在线上的那一步不算
      const gone = hd.bottom < line, on = tb.classList.contains('title-on');
      if (gone !== on) bad.push(`滚 ${Math.round(sc().scrollTop)}：作者那一行${gone ? '看不见了' : '还看得见'}，工具栏${on ? '写着' : '没写'}作者`);
    }
    return bad;
  }

  // 抖音竖屏，文字稿是全的那条：分栏、铺满
  await t.nav('抖音', 1000); SH.open('v01'); await w(800);
  t.ok($$('.detail-box .vd-line').length >= 30, '抖音「三分钟看懂…长记忆」的文字稿是全的，能一直往下滚', $$('.detail-box .vd-line').length);
  t.eq(await walk(9 / 16), [], '抖音分栏：往下滚时播放区停在工具栏下面，滚多少缩多少、最矮半个窗口高，宽高按 9:16、居中，缩的时候标题紧跟着它');
  covered('抖音分栏');
  t.eq(await author(), [], '抖音分栏：作者那一行一钻到停住的视频底下，工具栏就淡入作者；滚回来露出这一行，又藏起来');
  sc().scrollTop = 0; await w(200); await full(true);
  t.eq(await walk(9 / 16), [], '抖音铺满：一样停在工具栏下面、跟着缩');
  covered('抖音铺满');
  sc().scrollTop = 0; await w(200); await full(false);

  // 横屏：本来就不到半个窗口高，一直停在工具栏下面，不缩
  const k = n => `${String(Math.floor(n * 5 / 60)).padStart(2, '0')}:${String(n * 5 % 60).padStart(2, '0')}`;
  S.addItems([{ ...S.item('y01'), id: 'yt-long', title: '一段文字稿很长的横屏视频', saved: '2026-10-21 10:00', read: false, transcript: Array.from({ length: 40 }, (_, n) => ({ t: k(n), text: `横屏视频的第 ${n + 1} 句文字稿。` })) }]);
  await t.nav('YouTube', 1000); SH.open('yt-long'); await w(800);
  t.eq(await walk(16 / 9), [], '横屏分栏：一直停在工具栏下面，不缩');
  sc().scrollTop = 0; await w(200); await full(true);
  t.eq(await walk(16 / 9), [], '横屏铺满：一直停在工具栏下面（720 宽、405 高，不到半个窗口），不缩');
  sc().scrollTop = 0; await w(200); await full(false);

  // 真拖进来的竖屏视频（这里现做一段 180×320 的）：按它自己的比例停住、缩小
  const cv = Object.assign(document.createElement('canvas'), { width: 180, height: 320 }), g2 = cv.getContext('2d');
  const rec = new MediaRecorder(cv.captureStream(10), { mimeType: 'video/webm' }), parts = [];
  rec.ondataavailable = e => parts.push(e.data); rec.start();
  for (let n = 0; n < 5; n++) { g2.fillStyle = `hsl(${n * 60} 70% 50%)`; g2.fillRect(0, 0, 180, 320); await w(80); }
  await new Promise(r => { rec.onstop = r; rec.stop(); });
  await HM.takeFiles([new File(parts, '竖屏小视频.webm', { type: 'video/webm' })]); await w(1500);
  t.eq(await walk(9 / 16), [], '真拖进来的竖屏视频：按它自己的比例停在工具栏下面、跟着缩');
  return t.done();
})()
