// 地址：#/小红书?d=x01
// 小红书、Instagram 的详情两种排法：宽不下「图一栏 + 字一栏」时图在上、字在下——图铺满这一栏的宽，高按第一张图的比例一起放大，不缩在中间；
// 宽得下时（铺满窗口）左右排：左边图、右边作者正文评论，两栏一样高（最高到白块底下留一截），右边自己滑、图和页面都不动；每条笔记左右排都一样宽
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const B = s => { const e = $(s); if (!e) return null; const r = e.getBoundingClientRect(); return { x: Math.round(r.left), y: Math.round(r.top), w: Math.round(r.width), h: Math.round(r.height), r: Math.round(r.right) }; };
  const col = () => t.inner($('.detail-box .xd'));
  const ratio = id => { const f = S.item(id).images[0]; return Math.max(.75, Math.min(4 / 3, f.w / f.h)); };
  const side = () => !!$('.detail-box .xd.side');
  const full = async on => { if ((t.detail() === 'full') !== on) { SH.toggleFull(); await w(900); } };
  const IMG = t.px('--note-img-w'), SIDE = t.px('--note-side-w'), GAP = t.px('--detail-gutter');

  // 分栏：侧栏开着（详情窄）、收起（详情 792）都宽不下两栏，上下排
  for (const lbl of ['侧栏开着', '侧栏收起']) {
    if (lbl === '侧栏收起') { SH.toggleScope(); await w(900); }
    const f = B('.detail-box .xd-frame'), c = col();
    t.ok(!side() && f.w === c.w && f.x === c.x, `分栏、${lbl}：图在上、字在下，图和正文一样宽（铺满这一栏，不缩在中间）`, { side: side(), frame: f, col: c });
    t.ok(Math.abs(f.h - f.w / ratio('x01')) <= 1, `分栏、${lbl}：图的高按比例跟着放大，不压扁`, { frame: f, want: Math.round(f.w / ratio('x01')) });
  }

  // 铺满窗口：左右排
  await full(true);
  const f = B('.detail-box .xd-frame'), sd = B('.detail-box .xd-side'), panel = $('.detail-box .xd-side');
  t.ok(side() && f.w <= IMG && sd.w === SIDE && sd.x === f.r + GAP, `铺满：左右排，左边图最宽 ${IMG}，隔 ${GAP} 是右边一栏 ${SIDE} 宽`, { side: side(), frame: f, panel: sd });
  const tall = Math.min(Math.round(IMG / ratio('x01')), Math.round($('.detail-scroll').getBoundingClientRect().bottom) - f.y - GAP);
  t.ok(sd.y === f.y && sd.h === f.h && Math.abs(f.h - tall) <= 1, `两栏一样高：高按第一张图的比例，最高到白块底下留 ${GAP}`, { frame: f, panel: sd, want: tall });
  t.eq(getComputedStyle($('.detail-box .xd-slide img')).objectFit, 'contain', '左右排里图整张放进去，不裁');
  t.ok(Math.abs(f.w - Math.min(IMG, f.h * ratio('x01'))) <= 1, '高被白块限住时图按比例收窄，第一张图正好填满、两边不露灰条', { frame: f, want: Math.round(Math.min(IMG, f.h * ratio('x01'))) });
  const e = t.tbEdges($('.detail-box .xd'));   // 左边是关闭、退出铺满那一组
  t.ok(e.tbL === e.L && e.tbR === e.R, '工具栏和别的详情一样：左右两组贴着正文这一栏的两边（左边让开窗口按钮）', e);
  t.ok(panel.scrollHeight > panel.clientHeight && SH.detailScroll.scrollHeight <= SH.detailScroll.clientHeight + 1, '评论多时右边一栏自己能滑，整页不用滑', { panel: [panel.scrollHeight, panel.clientHeight], page: [SH.detailScroll.scrollHeight, SH.detailScroll.clientHeight] });
  panel.scrollTop = 400; await w(500);
  t.ok(B('.detail-box .xd-frame').y === f.y && SH.detailScroll.scrollTop === 0, '滑右边一栏：图不动、页面不动', { frame: B('.detail-box .xd-frame'), page: SH.detailScroll.scrollTop });
  t.ok($('.tb-detail').classList.contains('title-on'), '右边滑过作者那一行，工具栏淡入作者', $('.tb-detail').className);

  // 每条一样的位置：第一张图竖的、方的、没评论的，右边一栏都在同一个位置、图的右边都贴着同一条线（翻下一条时字不跳）
  const at = {};
  for (const [src, id] of [['小红书', 'x02'], ['Instagram', 'ig02'], ['Instagram', 'ig04']]) {
    await t.go(`#/${src}?d=${id}`, 1300); await full(true);
    at[id] = { side: side(), frame: B('.detail-box .xd-frame'), panel: B('.detail-box .xd-side') };
  }
  t.ok(Object.values(at).every(v => v.side && v.frame.r === f.r && v.panel.x === sd.x && v.panel.w === SIDE), '每条笔记、帖子左右排右边一栏都在同一个位置，图的右边贴着同一条线', at);
  t.ok(Math.abs(at.ig02.frame.h - IMG) <= 1, '方图那条两栏都是正方形那么高', at.ig02);

  // 退出铺满：回到上下排
  await full(false);
  t.ok(!side() && B('.detail-box .xd-frame').w === col().w, '退出铺满：回到图在上、字在下');
  return t.done();
})()
