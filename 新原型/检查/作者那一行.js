// 文章列表（Reddit、公众号、网页）每条的作者那一行永远是一行：名字、版块、时间不折行、不被挤扁；分类和「已入库」放最后，挤不下时只有它们带省略号截断；
// 「·」两边一样宽；行内按钮只在悬停、选中时出来
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const lineH = el => parseFloat(getComputedStyle(el).lineHeight);
  for (const n of ['Reddit', '公众号', '网页']) {
    await t.nav(n, 1000);
    const metas = $$('.list-scroll .ar-meta');
    t.ok(metas.length > 2, `${n}：列表里有文章`);
    // 一行：作者那一行比一行字高不了多少（行内按钮有 28 高，算一行）
    t.eq(metas.filter(m => m.getBoundingClientRect().height > 30).map(m => m.closest('[data-id]').dataset.id), [], `${n}：每条的作者那一行都只占一行`);
    const crushed = metas.flatMap(m => [...m.querySelectorAll('.ar-src, .meta-part')].filter(x => x.scrollWidth > x.clientWidth + 1 || x.getClientRects().length > 1).map(x => x.textContent));
    t.eq(crushed, [], `${n}：名字、版块、时间都完整，没被挤扁、没折行`);
    const uneven = metas.flatMap(m => [...m.querySelectorAll('.meta-dot')].map(d => { const r = d.getBoundingClientRect(), a = d.previousElementSibling.getBoundingClientRect(), b = d.nextElementSibling.getBoundingClientRect(); return Math.abs((r.left - a.right) - (b.left - r.right)); }).filter(x => x > .5));
    t.eq(uneven, [], `${n}：「·」左右两边空得一样多`);
    const plain = metas.find(m => { const r = m.closest('.ar'); return !r.classList.contains('sel') && !r.classList.contains('open'); });
    t.ok(plain && getComputedStyle(plain.querySelector('.ar-acts')).display === 'none', `${n}：没悬停、没选中的那条不显示行内按钮，不占地方`);
  }
  // Reddit 有版块：「r/版块」在名字和时间中间
  await t.nav('Reddit', 800);
  const it = S.item(SH.order[0]), first = $(`.list-scroll [data-id="${CSS.escape(it.id)}"] .ar-meta`);
  t.ok(it.sub && [...first.querySelectorAll('.meta-part')].map(x => x.textContent)[0] === it.sub, 'Reddit：版块写在名字后面、时间前面', [...first.querySelectorAll('.meta-part')].map(x => x.textContent));
  return t.done();
})()
