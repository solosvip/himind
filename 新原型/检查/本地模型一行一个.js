// 地址：#/设置/外观
// 设置 › 本地模型：每个模型一行——图标、名字、一句话说有什么用＋「了解更多」；右边按状态是「下载 5.6 GB」、下载进度条＋暂停，或下完以后的开关
// （原来每个模型一大块，「打开后 / 不打开」的要点列表塞在卡片里，像一篇文档）。对比和要下哪些都在「了解更多」的窗口里，点「下载」也先弹它说清楚
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const st = window.HMSettings, keep = { semantic: st.semantic, semP: st.semP, semPaused: st.semPaused, asr: st.asr, asrP: st.asrP, asrPaused: st.asrPaused };
  const rows = () => $$('.settings .set-card > .set-row');
  const ctl = r => r.lastElementChild;
  Object.assign(st, { semantic: false, semP: 0, semPaused: false, asr: false, asrP: 0, asrPaused: false });
  await t.go('#/设置/本地模型', 900);
  t.eq(rows().map(r => r.querySelector('.set-label').textContent), ['语义搜索', '本地语音识别'], '一组两行，一个模型一行');
  t.ok(!$('.settings .set-pc'), '页面上不再摊开「打开后 / 不打开」的要点列表');
  t.ok(rows().every(r => r.querySelector('.set-tile') && r.querySelector('.set-desc .set-more')), '每行有图标，说明后面跟着「了解更多」');
  t.eq(rows().map(r => ctl(r).textContent), ['下载 5.6 GB', '下载 1.5 GB'], '还没下载：右边是「下载 多大」');
  const more = $('.set-more'); more && more.click(); await w(500);
  t.ok($('.sheet .set-pc') && $('.sheet').textContent.includes('打开后') && $('.sheet').textContent.includes('魔搭社区'), '「了解更多」：窗口里是打开前后的对比、从哪下、放哪');
  await t.key('Escape', {}, 400);
  ctl(rows()[0]) && ctl(rows()[0]).click(); await w(500);
  const go = $$('.sheet .btn.primary').find(b => b.textContent === '下载 5.6 GB 并打开');
  t.ok(go, '点「下载」：先弹窗口说清楚，确认了才开始');
  go && go.click(); await w(700);
  const r0 = rows()[0];
  t.ok(r0.querySelector('.set-dl-bar') && ctl(r0).textContent === '暂停' && r0.querySelector('.set-desc').textContent.startsWith('正在下载'), '下载中：右边是进度条和「暂停」，说明写正在下哪一样');
  const pct = () => parseFloat((rows()[0].querySelector('.set-dl-bar i') || { style: {} }).style.width), p1 = pct(); await w(700);
  t.ok(pct() > p1, '进度条在走', [p1, pct()]);
  ctl(rows()[0]).click(); await w(400);
  t.ok(rows()[0].querySelector('.set-desc').textContent.startsWith('已暂停在') && ctl(rows()[0]).textContent === '继续', '点「暂停」：说明写停在多少，按钮变「继续」');
  Object.assign(st, { semantic: true, semP: 100, semPaused: false });
  await t.go('#/设置/外观', 300); await t.go('#/设置/本地模型', 700);
  t.ok(ctl(rows()[0]).classList.contains('switch') && ctl(rows()[0]).getAttribute('aria-checked') === 'true', '下完了：右边是开关，开着');
  const more2 = rows()[0].querySelector('.set-more'); more2 && more2.click(); await w(500);
  t.ok($$('.sheet .btn').some(b => b.textContent === '删除模型'), '下完了：「了解更多」窗口里能删除模型，把空间要回来');
  await t.key('Escape', {}, 400);
  Object.assign(st, keep);
  return t.done();
})()
