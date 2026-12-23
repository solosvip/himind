// X 的长列表换下页面以后，不再跟着滚动区算（滚动区各页共用）：换筛选、去别的来源以后，旧列表不再动；进过 X 的作者目录再去别处滚，不报错
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const errs = [], on = e => errs.push(e.message || String(e.reason));
  window.addEventListener('error', on); window.addEventListener('unhandledrejection', on);
  const scrollAround = async () => { for (let k = 0; k < 6; k++) { SH.listScroll.scrollTop += 1500; await w(60); } SH.listScroll.scrollTop = 0; await w(300); };

  await t.go('#/X', 1000);
  const old = $('.list-scroll .vl'), pads = () => [...old.querySelectorAll(':scope > .vl-pad')].map(p => p.style.height).join(' ');
  $$('.tb-list .seg button').find(b => b.textContent.trim() === '星标').click(); await w(1000);
  const before = pads(); await scrollAround();
  t.ok(!old.isConnected && pads() === before, '换了筛选以后，旧的那份列表不再跟着滚动算', [before, pads()]);

  await t.go('#/X/作者', 1000); await t.nav('小红书', 1000); await scrollAround();
  t.eq(errs, [], '进过 X 的作者目录，再去小红书上下滚，页面不报错');
  window.removeEventListener('error', on); window.removeEventListener('unhandledrejection', on);
  return t.done();
})()
