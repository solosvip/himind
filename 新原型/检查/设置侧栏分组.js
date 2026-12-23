// 地址：#/设置/AI 模型
// 设置的侧栏分成「AI」「资料」「其他」三组、带组名（照 Craft；原来 8 项排成一长串，看不出哪几项是一类）；搜索设置时只列找到的几页，不带组名
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const groups = () => { const out = []; $$('.sb-scope .scope-list > *').forEach(el => { if (el.classList.contains('scope-sec')) out.push([el.textContent, []]); else if (el.classList.contains('scope-row') && out.length) out[out.length - 1][1].push(el.dataset.key); }); return out; };
  t.eq(groups(), [['AI', ['AI 模型', '本地模型', '本地处理']], ['资料', ['资料库', '浏览器插件', '备份']], ['其他', ['外观']]], '三组：AI（模型、本地模型、本地处理）、资料（资料库、插件、备份）、其他（外观）');
  const first = $('.sb-scope .scope-list > :first-child'), search = $('.sb-scope .scope-search');
  t.ok(first.classList.contains('scope-sec') && first.getBoundingClientRect().top - search.getBoundingClientRect().bottom <= t.px('--sp-12') + .5, '第一组的组名紧接在搜索框下面，不多空一截');
  const input = $('.sb-scope .scope-search input');
  input.value = '备份'; input.dispatchEvent(new Event('input')); await w(300);
  t.eq([$$('.sb-scope .scope-sec').length, $$('.sb-scope .scope-row').map(r => r.dataset.key)], [0, ['备份']], '搜索设置时只列找到的，不带组名');
  input.value = ''; input.dispatchEvent(new Event('input'));
  return t.done();
})()
