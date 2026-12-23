// 侧栏的分类按住直接拖着换位置（不要把手），按下没挪动还是点开它；收藏的分类各来源共用一个顺序；知识库的条目能拖到知识库的分类上，⌘Z 撤销
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const pe = (type, el, x, y) => (el || window).dispatchEvent(new PointerEvent(type, { button: 0, clientX: x, clientY: y, bubbles: true, cancelable: true, pointerId: 1 }));
  const drag = async (row, dy, steps = 8, hold) => {
    const r = row.getBoundingClientRect(), x = r.left + 60, y = r.top + r.height / 2;
    pe('pointerdown', row, x, y); for (let k = 1; k <= steps; k++) { pe('pointermove', null, x, y + dy * k / steps); await w(30); }
    if (hold) await hold(); pe('pointerup', null, x, y + dy); row.click(); await w(500);
  };
  const cats = () => $$('.sb .scope-row[data-sort]').map(r => r.querySelector('.scope-label').textContent);

  await t.go('#/X', 900);
  const before = cats(), h0 = t.hash(), rowH = $$('.sb .scope-row[data-sort]')[1].getBoundingClientRect().top - $('.sb .scope-row[data-sort]').getBoundingClientRect().top;
  // 拖着的那一行的下边越过下面一行的一半，就和它换位置：往下拖两行高，落到第三个
  await drag($('.sb .scope-row[data-sort]'), rowH * 2, 8, async () => {
    t.eq($$('.sort-lift').length, 1, '拖着的那一行浮起来跟着手走');
    t.ok($$('.sort-shift').some(e => e.style.transform), '别的行让开');
  });
  const after = cats();
  t.eq(after, [before[1], before[2], before[0], ...before.slice(3)], '第一个分类往下拖两行高，落到第三个');
  t.eq(S.C.categories.map(c => c.name), after, '新顺序存进了数据');
  t.eq(t.hash(), h0, '拖完不会顺带点开它');
  await drag($$('.sb .scope-row[data-sort]').pop(), -200);
  t.eq(cats()[0], after[after.length - 1], '最后一个往上拖到顶');
  const top = $('.sb .scope-row[data-sort]'), key = top.dataset.key;
  await drag(top, 2);
  t.ok(t.hash().includes(key), '按下只挪了 2 像素，算是点开它', [t.hash(), key]);
  const order = cats();
  await t.nav('公众号');
  t.eq(cats(), order, '换到公众号，分类是同一个顺序');

  // 知识库：分类拖动；条目拖到分类上
  await t.go('#/知识库', 1000);
  const dirs = () => $$('.sb .scope-row[data-sort]').map(r => r.querySelector('.scope-label').textContent);
  const d0 = dirs(), i = d0.indexOf('方法与框架');
  await drag($$('.sb .scope-row[data-sort]')[i], -70);
  t.eq(dirs().indexOf('方法与框架'), i - 2, '知识库的分类也能拖（「方法与框架」往上两格）');
  const kr = $('.list-scroll .kb-row[data-id="k05"]'), tgt = $$('.sb .scope-row[data-sort]').find(r => r.textContent.includes('写作参考'));
  tgt.scrollIntoView({ block: 'center' }); await w(200);   // 侧栏底下压着任务条，目标行要露出来才放得上
  const a = kr.getBoundingClientRect(), b = tgt.getBoundingClientRect(), dir0 = S.entry('k05').dir;
  pe('pointerdown', kr.querySelector('.kb-row-top'), a.left + 40, a.top + 10);
  for (let k = 1; k <= 10; k++) { pe('pointermove', null, a.left + 40 + (b.left + 60 - a.left - 40) * k / 10, a.top + 10 + (b.top + 15 - a.top - 10) * k / 10); await w(40); }
  t.ok((($('.dt-label') || {}).textContent || '').includes('写作参考'), '拖着条目到「写作参考」上，提示会放进哪里', ($('.dt-label') || {}).textContent);
  pe('pointerup', null, b.left + 60, b.top + 15); await w(900);
  const moved = S.entry('k05').dir;
  t.ok(moved !== dir0, '松手：条目挪进了「写作参考」', moved);
  await t.key('z', { metaKey: true }, 500);
  t.eq(S.entry('k05').dir, dir0, '⌘Z 撤销，条目回到原来的分类');
  return t.done();
})()
