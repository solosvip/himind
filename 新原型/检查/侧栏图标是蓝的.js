// 侧栏导航（知识库、各来源）的图标是强调色，选中的那一行也不变（原来全是灰的，整个界面单调）；窗口到后台时变灰（和访达一样）；
// 下面那一栏（分类、作者、设置目录）的图标照旧是灰的，免得满屏都是蓝
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const col = el => getComputedStyle(el).color;
  const paint = v => { const d = document.body.appendChild(document.createElement('i')); d.style.color = v; const c = col(d); d.remove(); return c; };
  const ACCENT = paint('var(--c-accent)'), ICON = paint('var(--c-icon)');
  const nav = () => $$('.sb-nav .sb-row:not([hidden]) .sb-lead');
  const keep = SH.win.dataset.inactive;
  delete SH.win.dataset.inactive;
  t.ok(nav().length > 3 && nav().every(i => col(i) === ACCENT), '知识库和各来源的图标是强调色', nav().map(col).slice(0, 3));
  t.eq(col($('.sb-nav .sb-row.on .sb-lead')), ACCENT, '选中的那一行图标也还是强调色');
  t.ok($$('.sb-scope .scope-lead').every(i => col(i) !== ACCENT), '下面那一栏（分类、作者）的图标不是强调色');
  SH.win.dataset.inactive = ''; await w(100);
  t.ok(nav().every(i => col(i) === ICON), '窗口在后台：导航图标变灰', nav().map(col).slice(0, 2));
  if (keep === undefined) delete SH.win.dataset.inactive; else SH.win.dataset.inactive = keep;
  return t.done();
})()
