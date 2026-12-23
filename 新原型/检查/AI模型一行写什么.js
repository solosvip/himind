// 地址：#/设置/AI 模型
// 设置 › AI 模型：每个模型一行只写好认的——平台的图标块、名字、「OpenRouter · 用在 2 项功能」（原来写等宽字的模型代号和接口地址，像配置文件），
// 代号和地址收进编辑窗口；换了功能分配，「用在几项」跟着变；「添加模型…」的加号和上面的图标块一列、字和名字对齐；功能分配的下拉一样宽，右边一列整齐
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const st = window.HMSettings, keep = { ...st.assign };
  const rows = () => $$('.set-group')[0].querySelectorAll('.set-card > .set-row');
  const descOf = name => { const r = [...rows()].find(r => r.querySelector('.set-label').textContent === name); return r && r.querySelector('.set-desc').textContent; };
  t.ok(!$$('.set-group')[0].querySelector('.set-mono'), '模型那一组不再写等宽字的代号和地址');
  t.eq([...rows()].map(r => r.querySelector('.set-desc').textContent), ['OpenRouter · 用在 2 项功能', 'Anthropic · 用在 2 项功能', '本机 · 用在 1 项功能'], '每行下面写平台和用在几项功能');
  t.ok([...rows()].every(r => r.firstElementChild.classList.contains('set-tile')), '每行前面是平台的图标块');
  const box = el => el ? el.getBoundingClientRect() : {}, tile = box(rows()[0].querySelector('.set-tile')), name = box(rows()[0].querySelector('.set-label'));
  const add = $('.set-add'), at = box(add.querySelector('.set-tile')), range = document.createRange();
  range.selectNodeContents(add.lastChild);
  t.ok(at.left != null && at.left === tile.left && at.width === tile.width, '「添加模型…」的加号和上面的图标块同一列、一样大', [at.left, tile.left, at.width, tile.width]);
  t.eq(Math.round(range.getBoundingClientRect().left), Math.round(name.left), '「添加模型…」的字和上面的名字对齐');
  const pops = $$('.set-popup').map(p => Math.round(p.getBoundingClientRect().width));
  t.ok(pops.length === 5 && pops.every(x => x === pops[0]), '功能分配的五个下拉一样宽', pops);
  t.eq(new Set($$('.set-popup').map(p => Math.round(p.getBoundingClientRect().right))).size, 1, '下拉的右边在一条线上');
  // 公众号整理从 Freetoken 换成 Claude 强
  $$('.set-popup')[1].click(); await w(400);
  const item = $$('.menu .menu-item').find(b => b.textContent.includes('Claude 强'));
  item && item.click(); await w(500);
  t.eq([descOf('Claude 强'), descOf('Freetoken 免费')], ['Anthropic · 用在 3 项功能', '本机 · 还没分配功能'], '换了功能分配，「用在几项」跟着变');
  Object.assign(st.assign, keep);
  // 代号和地址在编辑窗口里
  rows()[1].querySelector('.icon-btn').click(); await w(400);
  $$('.menu .menu-item').find(b => b.textContent.includes('编辑')).click(); await w(500);
  const vals = $$('.sheet input').map(i => i.value);
  t.ok(vals.includes('claude-opus-5-5') && vals.includes('https://api.anthropic.com/v1'), '模型代号和接口地址在编辑窗口里', vals);
  await t.key('Escape', {}, 400);
  return t.done();
})()
