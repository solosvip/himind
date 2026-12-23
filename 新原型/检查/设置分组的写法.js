// 地址：#/设置/AI 模型
// 设置每组的写法：组标题（13 半粗、深色）下面紧跟一行玻璃上也看得清的灰色说明，先说清楚再给操作（原来说明写在组下面的小字里，看完操作才看到）；
// 标题、说明和块里每行的字对在同一条竖线上；组下面的小字只留真要提醒的话（备份密码、处理时电脑不睡眠），别的页没有
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const css = (el, k) => getComputedStyle(el)[k];
  const paint = v => { const d = document.body.appendChild(document.createElement('i')); d.style.color = v; const c = css(d, 'color'); d.remove(); return c; };
  const TEXT = paint('var(--c-text)'), TEXT2 = paint('var(--c-text-2-glass)');
  const WARN = { 备份: 1, 本地处理: 1 };
  for (const tab of ['AI 模型', '本地模型', '本地处理', '备份', '浏览器插件', '外观', '资料库']) {
    await t.go('#/设置/' + tab, 900);
    const heads = $$('.settings .set-group-h');
    const bad = heads.map(hd => {
      const tt = hd.querySelector('.set-group-t'), d = hd.querySelector('.set-group-d'), card = hd.parentElement.querySelector('.set-card');
      if (!tt) return null;
      const L = Math.round(card.getBoundingClientRect().left + t.px('--sp-16'));
      const probs = [];
      if (css(tt, 'fontSize') !== '13px' || css(tt, 'fontWeight') !== '600' || css(tt, 'color') !== TEXT) probs.push('标题样式');
      if (Math.round(tt.getBoundingClientRect().left) !== L) probs.push('标题没对齐行里的字');
      if (d && (d.getBoundingClientRect().top < tt.getBoundingClientRect().bottom - 1 || css(d, 'color') !== TEXT2 || css(d, 'fontSize') !== '12px')) probs.push('说明不在标题下面或不是灰色小字');
      if (d && Math.round(d.getBoundingClientRect().left) !== L) probs.push('说明没对齐');
      return probs.length ? tt.textContent + '：' + probs.join('、') : null;
    }).filter(Boolean);
    t.ok(heads.some(hd => hd.querySelector('.set-group-t')), `${tab}：有组标题`);
    t.eq(bad, [], `${tab}：组标题 13 半粗深色、说明紧跟在下面是玻璃上也看得清的灰色小字，都和行里的字对齐`);
    t.eq($$('.settings .set-foot').length > 0, !!WARN[tab], WARN[tab] ? `${tab}：组下面留着要提醒的话` : `${tab}：组下面没有小字（说明都挪到标题下面了）`);
  }
  await t.go('#/设置/AI 模型', 900);
  t.ok(($('.set-group-d') || {}).textContent, 'AI 模型：「模型」下面先说这些模型用在哪');
  $('.set-add').click(); await w(500);
  t.ok($('.sheet') && $('.sheet').textContent.includes('钥匙串'), '密钥存在钥匙串的说明挪进了添加模型的窗口里（填密钥的地方）');
  await t.key('Escape', {}, 400);
  return t.done();
})()
