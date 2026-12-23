// 地址：#/知识库?d=k01
// 知识库条目里的提示框（蓝的「和我的关系」、黄的「局限和坑」这些）都排在正文里、看得见——蓝色那一类原来和按钮的悬停说明同名，整块被当成悬停说明藏到了窗口左上角；
// 改名以后按钮的悬停说明照样能出来、移开就收起
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const art = $('.detail-box .entry').getBoundingClientRect(), cos = $$('.detail-box .en-callout');
  const look = c => { const r = c.getBoundingClientRect(), cs = getComputedStyle(c); return { cls: c.className, pos: cs.position, opacity: +cs.opacity, top: Math.round(r.top), x: Math.round(r.left), w: Math.round(r.width) }; };
  const inText = v => v.pos === 'static' && v.opacity === 1 && v.w > 0 && v.x >= Math.round(art.left) && v.x + v.w <= Math.round(art.right) && v.top >= Math.round(art.top);
  t.ok(cos.length >= 2 && cos.some(c => c.classList.contains('tip')), '这一条有蓝色的提示框（和我的关系）', cos.map(c => c.className));
  t.ok(cos.every(c => inText(look(c))), '每个提示框都排在正文里、看得见', cos.map(look));

  const btn = $('.tb-detail button[title], .tb-detail button[data-tip]'), words = btn.getAttribute('title') || btn.dataset.tip;
  btn.dispatchEvent(new PointerEvent('pointerover', { bubbles: true, pointerType: 'mouse' })); await w(700);
  const tip = $('.tooltip.on'), b = btn.getBoundingClientRect(), r = tip && tip.getBoundingClientRect();
  t.ok(!!tip && tip.textContent.replace(/\s/g, '') === words.replace(/\s/g, '') && r.top >= b.bottom, '鼠标停在按钮上：悬停说明照样出来，在按钮下面', tip ? { text: tip.textContent, top: Math.round(r.top), btn: Math.round(b.bottom) } : '没出来');
  btn.dispatchEvent(new PointerEvent('pointerout', { bubbles: true, pointerType: 'mouse', relatedTarget: document.body })); await w(300);
  t.ok(!$('.tooltip.on'), '鼠标移开：说明收起');
  return t.done();
})()
