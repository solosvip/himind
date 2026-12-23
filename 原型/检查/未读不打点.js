// 条目上不打未读的蓝点（各来源的列表、搜索结果都是）：未读只看侧栏的浅灰数字和「未读」筛选；打开 0.7 秒照样算读过
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const seg = async label => { $$('.tb-list .seg button').find(b => b.textContent.trim() === label).click(); await w(1200); };
  const probe = document.body.appendChild(document.createElement('i')); probe.style.background = 'var(--color-primary)';
  const accent = getComputedStyle(probe).backgroundColor; probe.remove();
  // 列表里不大于 12 的强调色小块就是点（「生成阅读页中」那种处理中的呼吸点不算）
  const dots = () => $$('.list-scroll *').filter(el => {
    if (el.closest('.proc-dot')) return false;
    const r = el.getBoundingClientRect();
    return r.width > 0 && r.width <= 12 && r.height <= 12 && getComputedStyle(el).backgroundColor === accent;
  }).length;
  // 把第 2–4 条标成未读（第 1 条开着，0.7 秒后会被标成读过），再数点
  const markSome = async () => { const ids = SH.order.slice(1, 4); S.setRead(ids, false, true); await w(400); return ids.filter(id => SH.listScroll.querySelector(`[data-id="${id}"]`)).length; };

  for (const s of S.SOURCES) {
    await t.nav(s.n, 900);
    const shown = await markSome();
    t.ok(shown > 0 && dots() === 0, `${s.n}：列表里看得见未读的条目，但上面没有蓝点`, [shown, dots()]);
  }
  await t.nav('X');
  HM.search.go({ src: null, q: '一人', cat: null, author: null, time: null }); await w(1200);
  const shown = await markSome();
  t.ok(shown > 0 && dots() === 0, '搜索结果里未读的条目也没有蓝点', [shown, dots()]);

  // 未读还看得到：侧栏的浅灰数字、「未读」筛选
  await t.nav('X'); await w(900);
  const side = () => +($('.sb-nav .sb-row[data-ws="X"] .sb-count') || {}).textContent;
  t.eq(side(), S.unreadCount('tweet'), '侧栏 X 右边的浅灰数字是未读数');
  await seg('未读');
  t.ok(SH.order.length > 0 && SH.order.every(id => !S.item(id).read || id === t.opened()), '切到「未读」只列未读的', SH.order.length);
  const next = SH.order.find(id => !S.item(id).read), before = side();
  SH.open(next); await w(900);
  t.eq(side(), before - 1, '点开一条未读的，0.7 秒后算读过，侧栏数字减 1');
  return t.done();
})()
