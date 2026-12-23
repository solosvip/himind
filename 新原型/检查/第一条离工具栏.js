// 每个列表最上面的第一样东西离工具栏一样远（量到选中托盘的顶边）：一行一行的列表、卡片墙、作者页的作者卡、废纸篓的说明、搜索结果、作者目录；
// 用键盘、时间轴滚到某一条时，它也停在这个位置，不钻到工具栏下面
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const TB = t.px('--toolbar-h', SH.win), GAP = t.px('--list-top'), at = TB + GAP;
  const L = () => SH.listScroll;
  const y = el => el.getBoundingClientRect().top - L().getBoundingClientRect().top;   // 离列表栏顶多远
  const plateTop = el => y(el) + (parseFloat(getComputedStyle(el, '::before').top) || 0);   // 选中托盘的顶边（卡片的托盘比卡片大一圈）
  const near = (a, b) => Math.abs(a - b) < 1.5;
  const down = async n => { L().dispatchEvent(new MouseEvent('mousedown', { bubbles: true })); for (let i = 0; i < n; i++) await t.key('ArrowDown', {}, 120); await w(500); };
  const cur = () => SH.rowEl([...S.sel.ids][0]);

  t.ok(GAP >= 12, '列表顶部留白是一个统一的值', GAP);
  for (const s of [...S.SOURCES.map(x => x.n), '知识库']) {
    await t.nav(s, 1000);
    t.ok(near(plateTop(SH.rowEl(SH.order[0])), at), `${s}：第一条离工具栏 ${GAP}`, Math.round(plateTop(SH.rowEl(SH.order[0])) - TB));
  }

  await t.go('#/X/废纸篓', 1100);
  t.ok(near(y($('.list-scroll .list-note')), at), 'X 废纸篓：最上面那行说明离工具栏一样远', Math.round(y($('.list-scroll .list-note')) - TB));
  await t.go('#/小红书', 1100); S.setTrash([SH.order[1]], true); await t.go('#/小红书/废纸篓', 1100);   // 废纸篓跟着走：直接换地址，不点侧栏
  t.ok(near(y($('.list-scroll .list-note')), at), '小红书废纸篓：说明也离工具栏一样远', Math.round(y($('.list-scroll .list-note')) - TB));
  S.undo(); await w(300);
  for (const s of ['小红书', '抖音']) {
    await t.nav(s, 900); $('.sb .scope-row.author').click(); await w(1100);
    t.ok(near(y($('.list-scroll .card-author')), at), `${s}作者页：作者卡离工具栏一样远`, Math.round(y($('.list-scroll .card-author')) - TB));
  }
  await t.nav('X', 900); HM.search.go({ src: null, q: '一人', cat: null, author: null, time: null }); await w(1200);
  t.ok(near(y($('.sx-list').firstElementChild), at), '搜索结果：第一组离工具栏一样远', Math.round(y($('.sx-list').firstElementChild) - TB));
  await t.go('#/X/作者', 1100);
  const field = $('.list-scroll .dir-filter > *');
  t.ok(near(y(field), at), '作者目录：筛选框离工具栏一样远', Math.round(y(field) - TB));

  // 键盘往上移、时间轴跳到某一天：那一条停在第一条的位置
  for (const s of ['公众号', 'X', '小红书']) {
    await t.nav(s, 1000); await down(6);
    L().scrollTop += plateTop(cur()) - TB - 30; await w(400);   // 让选中的那条一半钻到工具栏下面
    await t.key('ArrowUp', {}, 900);
    t.ok(near(plateTop(cur()), at), `${s}：按 ↑ 移到上面那条，它停在第一条的位置`, Math.round(plateTop(cur()) - TB));
  }
  await t.nav('X', 1000);
  const scrub = $('.list-pane .scrub'); scrub.focus(); await t.key('ArrowDown', {}, 900, scrub);
  t.ok($$('.list-scroll .tw').some(r => near(plateTop(r), at)), '时间轴跳到下一天：那天的第一条停在第一条的位置', $$('.list-scroll .tw').map(r => Math.round(plateTop(r) - TB)).filter(v => v > -200 && v < 200));
  return t.done();
})()
