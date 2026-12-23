// 进知识库的窗口对齐：页头和快捷键一览那种弹出窗口一样高，步骤条和标题在同一行上下居中（原来差 9）；第 1 步左边的名字和右边控件的字在同一条基线上，
// 右边一列左右边对齐（原来勾选框缩进 8、胶囊右边短 8），表单控件一样高；第 2 步每项打勾前后字不往右跳（原来跳 6）
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const R = el => el.getBoundingClientRect(), mid = el => { const r = R(el); return Math.round(r.top + r.height / 2); };
  const base = el => { const n = [el, ...el.querySelectorAll('*')].flatMap(e => [...e.childNodes]).find(x => x.nodeType === 3 && x.textContent.trim()), r = document.createRange(); r.selectNodeContents(n); return Math.round(r.getBoundingClientRect().bottom); };
  await t.nav('X', 1000);
  const id = SH.order.find(i => !S.item(i).kb); SH.open(id, { replace: true }); await w(400);
  await t.key('l', {}, 1300);
  const head = $('.sheet-head');
  t.eq(mid($('.ing-steps')), mid($('.sheet-title')), '步骤条和标题「进知识库」在同一行上下居中');
  const h1 = Math.round(R(head).height);
  const off = $$('.ing-field').map(f => [f.querySelector('.ing-label').textContent, base(f.querySelector('.ing-label')), base(f.children[1].firstChild)]).filter(([, a, b]) => Math.abs(a - b) > 1);
  t.eq(off, [], '第 1 步：左边的名字和右边控件第一行字在同一条基线上');
  const lefts = [...new Set([...$$('.ing-field > div:last-child > :first-child'), ...$$('.ing-rel-row .check-box')].map(e => Math.round(R(e).left)))];
  t.eq(lefts.length, 1, '第 1 步：右边一列（分段、下拉、标签、勾选框）左边对齐', lefts);
  const rights = [...new Set([$('.ing-src'), ...$$('.ing-rel-row > :last-child'), $$('.sheet-foot .btn').pop()].map(e => Math.round(R(e).right)))];
  t.eq(rights.length, 1, '第 1 步：原文框、相关条目的胶囊、底下的按钮右边对齐', rights);
  t.eq([...new Set($$('.ing .seg-plain, .ing .select').map(e => Math.round(R(e).height)))], [t.px('--h-field')], '第 1 步：分段和下拉一样高（表单框的高度）');
  await t.key('Enter', {}, 900);
  const xs = $$('.ing-dim').map(d => { const r = document.createRange(); r.selectNodeContents(d.lastChild); return Math.round(r.getBoundingClientRect().left); });
  t.ok($$('.ing-dim.done').length && $$('.ing-dim:not(.done)').length && new Set(xs).size === 1, '第 2 步：打了勾的和还在等的，字的左边对齐（打勾时字不往右跳）', xs);
  await t.key('Escape', {}, 500);
  await t.key('?', {}, 600);
  t.eq(Math.round(R($('.sheet-head')).height), h1, '进知识库和快捷键一览，弹出窗口的页头一样高');
  return t.done();
})()
