// 地址：#/设置/资料库
// 设置的「图片」并进「资料库」：原来「图片」单独一页、只有一根滑杆，大半页空着；资料库那一页讲的就是占多少空间，图片存多清楚放在那里正合适。设置从 8 页变成 7 页
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const tabs = () => $$('.sb-scope .scope-row').map(r => r.dataset.key);
  t.eq(tabs().length === 7 && !tabs().includes('图片'), true, '设置一共 7 页，没有单独的「图片」', tabs());
  const titles = $$('.settings .set-group-t').map(x => x.textContent);
  t.eq(titles, ['资料库文件夹', '图片'], '资料库：先是文件夹和占用空间，下面一组是图片');
  t.ok($$('.set-label').some(l => l.textContent === '图片质量') && $('.set-range'), '资料库：图片质量的滑杆在这一页');
  const input = $('.sb-scope .scope-search input');
  input.value = '图片'; input.dispatchEvent(new Event('input')); await w(300);
  t.eq(tabs(), ['资料库'], '搜索设置「图片」：找到资料库');
  input.value = ''; input.dispatchEvent(new Event('input'));
  return t.done();
})()
