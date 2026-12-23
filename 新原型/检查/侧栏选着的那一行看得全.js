// 侧栏下面那一栏（来源的分类、作者、废纸篓；设置的各项）选着的那一行完整露出来：原来设置的最后一项点了以后还半截压在底下，
// 直接进某个来源的废纸篓，废纸篓那一行在窗口外面
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const full = () => { const l = $('.sb-scope .scope-list'), r = $('.sb-scope .scope-row.on'); if (!r) return 'no row'; const a = l.getBoundingClientRect(), b = r.getBoundingClientRect(); return b.top >= a.top - .5 && b.bottom <= a.bottom + .5; };
  await t.go('#/设置', 1200);
  const last = $$('.sb-scope .scope-row').pop(); last.click(); await w(700);
  t.eq(full(), true, `设置里点最后一项「${last.dataset.key}」：这一行完整露出来`);
  await t.go('#/X', 1000);
  await t.go('#/抖音/废纸篓', 1200);
  t.eq(full(), true, '进抖音的废纸篓：侧栏里「废纸篓」那一行完整露出来');
  return t.done();
})()
