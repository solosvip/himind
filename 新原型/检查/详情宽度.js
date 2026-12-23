// 同一种内容一样宽：读的一组（X、Reddit、公众号、网页、文件、知识库）正文一样宽、左边对齐，看的一组（小红书、Instagram、抖音、哔哩哔哩、YouTube、视频）一样宽，
// 小红书、Instagram 宽得下时左右排，是第二档宽（图一栏 + 字一栏）；
// 分栏和铺满窗口一样宽（铺满只是外面多垫一张纸）；视频的播放区和小红书的图一样铺满这一栏，高按视频的比例（抖音竖屏、真拖进来的竖屏视频也一样，只是高最多到看得见的高度减 --vd-title-room）；
// 知识库和 MD 的目录是正文左边单独一栏：目录开着关着、有没有小标题，正文都不挪、不变窄
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const READ = t.px('--detail-read-w'), MEDIA = t.px('--detail-media-w'), NOTE = t.px('--note-img-w') + t.px('--detail-gutter') + t.px('--note-side-w');
  // 详情比这一档窄时正文占满详情、两边各留 --detail-gutter：13 寸（1440 宽）收起侧栏时详情的白块 752，看的一组就是 696
  const fit = want => Math.min(want, $('.detail-scroll').clientWidth - 2 * t.px('--detail-gutter'));
  const body = () => {
    const el = $('.detail-box .td, .detail-box .reading, .detail-box .entry, .detail-box .fl-doc, .detail-box .xd, .detail-box .vd'); return el ? t.inner(el) : null;
  };
  const full = async on => { if ((t.detail() === 'full') !== on) { SH.toggleFull(); await w(900); } };
  const tocShown = () => { const a = $('.detail-box .entry-toc'); return !!a && getComputedStyle(a).display !== 'none'; };
  const tocBtn = () => $('.tb-detail .cap-btn[title="目录"]');
  // 每组都看：分栏（收起侧栏，详情才宽得下整栏）和铺满，文件看一个 PDF 一个 MD；分栏时小红书、Instagram 宽不下左右排，和视频一样宽
  const READS = ['X', 'Reddit', '公众号', '网页', '文件', '文件 MD', '知识库'], WALL = ['小红书', 'Instagram'], PLAY = ['抖音', '哔哩哔哩', 'YouTube', '视频'];
  const plan = { 分栏: [['读的一组', READ, READS], ['看的一组', MEDIA, [...WALL, ...PLAY]]], 铺满: [['读的一组', READ, READS], ['看的一组', MEDIA, PLAY], ['小红书、Instagram 左右排', NOTE, WALL]] };
  SH.toggleScope(); await w(900);
  for (const mode of ['分栏', '铺满']) {
    for (const [g, want, names] of plan[mode]) {
      const got = {}, exp = {};
      for (const n of names) {
        await t.nav(n.split(' ')[0], 1000);
        if (n === '文件 MD') { SH.open('fl04'); await w(600); }
        await full(mode === '铺满'); got[n] = body(); exp[n] = fit(want); await full(false);
      }
      t.ok(names.every(n => got[n] && got[n].w === exp[n]), `${mode}：${g}正文都是 ${want} 宽（详情不够宽时占满详情、两边各留一条）`, names.map(n => `${n} ${got[n] && got[n].w}（应该 ${exp[n]}）`).join('，'));
      t.ok(names.every(n => got[n] && got[n].x === got[names[0]].x), `${mode}：${g}正文左边对齐在同一条线上`, names.map(n => `${n} ${got[n] && got[n].x}`).join('，'));
    }
  }

  // 视频的播放区铺满这一栏的宽，高按视频的比例：横屏 16:9，抖音竖屏 9:16；竖屏的高最多到看得见的高度减 --vd-title-room（一打开就看得到标题），宽跟着按比例收
  const player = () => { const r = $$('.detail-box .vd-player').pop().getBoundingClientRect(); return { w: Math.round(r.width), h: Math.round(r.height) }; };   // 换条时新旧两份详情会叠着过渡一下，取新的那份
  const shaped = (p, r) => {
    const sc = $('.detail-scroll'), h = Math.min(fit(MEDIA) / r, sc.clientHeight - t.px('padding-top', sc) - t.px('--vd-title-room'));
    return Math.abs(p.h - h) <= 1 && Math.abs(p.w - h * r) <= 1;
  };
  for (const mode of ['分栏', '铺满']) {
    const got = {};
    for (const n of PLAY) { await t.nav(n, 1000); await full(mode === '铺满'); const p = player(); got[n] = { ...p, 对: shaped(p, n === '抖音' ? 9 / 16 : 16 / 9) }; await full(false); }
    t.ok(PLAY.every(n => got[n].对), `${mode}：视频的播放区铺满这一栏（${MEDIA} 宽，详情不够宽时占满详情），抖音竖屏高按 9:16、最高到看得见的高度减 ${t.px('--vd-title-room')}`, got);
  }
  // 真拖进来的竖屏视频（这里现做一段 180×320 的）：按它自己的比例铺满这一栏，不缩在黑框中间
  const cv = Object.assign(document.createElement('canvas'), { width: 180, height: 320 }), g2 = cv.getContext('2d');
  const rec = new MediaRecorder(cv.captureStream(10), { mimeType: 'video/webm' }), parts = [];
  rec.ondataavailable = e => parts.push(e.data); rec.start();
  for (let k = 0; k < 5; k++) { g2.fillStyle = `hsl(${k * 60} 70% 50%)`; g2.fillRect(0, 0, 180, 320); await w(80); }
  await new Promise(r => { rec.onstop = r; rec.stop(); });
  await HM.takeFiles([new File(parts, '竖屏小视频.webm', { type: 'video/webm' })]); await w(1500);
  t.ok(shaped(player(), 9 / 16), '真拖进来的竖屏视频：按它自己的比例，和抖音一样高最多到看得见的高度减标题那一截', player());
  const vid = S.bySource('video').find(x => x.file === '竖屏小视频.webm').id;
  SH.open(S.bySource('video').find(x => x.id !== vid).id); await w(600);
  SH.open(vid);   // 详情开着时换一条是当场排好的：这时量，视频还没来得及读出画面比例
  const p0 = player();   // 这时详情还没排版：比例要已经是竖的（高最多多少由排版后第一帧前的 ResizeObserver 收，量不到中间态）
  t.ok(Math.abs(p0.h - p0.w * 16 / 9) <= 1, '再打开它：一出来就是竖的，不先按横屏排再跳', p0);
  await w(100); t.ok(shaped(player(), 9 / 16), '排好以后：高也收到看得见的高度减标题那一截', player());

  // 目录：铺满时摆在正文左边；收起、展开目录，正文不挪
  await t.nav('知识库', 1000); await full(true);
  const kb = body();
  t.ok(tocShown() && $('.detail-box .entry-toc').getBoundingClientRect().right <= kb.x - t.px('--toc-gap'), '知识库铺满：目录是正文左边单独的一栏');
  tocBtn().click(); await w(700);
  t.ok(!tocShown() && body().x === kb.x && body().w === kb.w, '收起目录：正文不挪、不变宽', [body(), kb]);
  tocBtn().click(); await w(700);
  t.ok(tocShown() && body().x === kb.x, '再展开目录：正文还在原处');
  await full(false);

  // 没有小标题的 MD：也有目录，目录里只有标题；正文和别的文档在同一个位置
  S.addItems([{ id: 'md-plain', source: 'file', file: '只有一段话.md', title: '只有一段话', ext: 'MD', size: '1 KB', saved: '2026-10-21 09:00', summary: '',
    md: '# 一段没有小标题的笔记\n\n第一段。\n\n第二段。', cats: [], read: false, starred: false, trashed: false, kb: null }]);
  await t.nav('文件', 1000); SH.open('md-plain'); await w(700); await full(true);
  const links = $$('.detail-box .entry-toc .toc-list a').map(a => a.textContent);
  t.ok(tocShown() && links.length === 1 && links[0] === '一段没有小标题的笔记', '没有小标题的 MD 铺满时也有目录，只写标题', links);
  t.eq(body().x, kb.x, '它的正文和知识库条目在同一个位置');
  await full(false);
  t.eq(body() && body().w, READ, `字很短的文档分栏时正文也是 ${READ} 宽，不按字数收窄`);
  t.ok(!tocShown() && !!tocBtn(), '分栏时放不下目录：藏起来，工具栏上还有目录按钮');
  tocBtn().click(); await w(500);
  t.eq($$('.toc-pop .toc-list a').map(a => a.textContent), ['一段没有小标题的笔记'], '点目录按钮弹出小目录');
  return t.done();
})()
