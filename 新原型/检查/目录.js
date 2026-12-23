// 地址：#/知识库?d=k05
// 知识库条目的目录：分栏时收在工具栏的目录按钮里；铺满时左边是真正的目录，点一项页面滑过去（不是一下跳过去），滚到哪节哪节亮
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const sc = SH.detailScroll, toc = () => $('.detail-box .entry-toc');
  const vis = () => !!toc() && getComputedStyle(toc()).display !== 'none';
  const on = () => ($('.entry-toc a.on') || {}).textContent;
  const btn = () => $$('.tb-detail .cap-btn').find(b => b.title === '目录');

  t.ok(!vis(), '分栏时左边不放目录（太窄）');
  btn().click(); await w(400);
  t.ok($$('.toc-pop a').length > 3, '分栏时点工具栏的目录按钮，弹出小目录', $$('.toc-pop a').length);
  HM.closeFloat(); await w(200);

  SH.toggleFull(); await w(900);
  t.ok(vis(), '铺满时左边出现目录');
  t.ok($$('.entry-toc a.lv2').length > 0, '目录有两级（节、节里的小标题）');
  const a = $$('.entry-toc a').find(x => x.textContent === '换城市');
  a.click(); await w(100); const mid = sc.scrollTop; await w(700);
  const tgt = $('[id="sec-变体写法/换城市"]');
  const gap = Math.round(tgt.getBoundingClientRect().top - sc.getBoundingClientRect().top);
  t.ok(mid > 0 && mid < sc.scrollTop, '点目录项，页面是滑过去的（0.1 秒时还在半路）', [Math.round(mid), Math.round(sc.scrollTop)]);
  const want = t.px('--toolbar-h', SH.win) + t.px('--sp-24');   // 工具栏盖在滚动区里时先让开它，再空 24
  t.ok(Math.abs(gap - want) <= 2, `停下时那个小标题在工具栏下面一点（离滚动区顶 ${want}）`, gap);
  t.eq(on(), '换城市', '点到的那项亮起来');
  sc.scrollTop = 0; await w(300);
  t.eq(on(), $('.entry-toc a').textContent, '滚回顶，第一项亮');
  sc.scrollTop = sc.scrollHeight; await w(300);
  t.eq(on(), $$('.entry-toc a').pop().textContent, '滚到底，最后一项亮');
  btn().click(); await w(700);
  t.ok(!vis() && !btn().classList.contains('on'), '点目录按钮收起目录');
  btn().click(); await w(700);
  t.ok(vis() && btn().classList.contains('on'), '再点展开');
  return t.done();
})()
