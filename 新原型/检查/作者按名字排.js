// 作者目录按名字排：按完整拼音（和通讯录一样），「阿白…」全在「阿北…」前面，英文名按字母（Ada 在 Alex 前面）；原来拿首字母串比，阿北、阿白交替出现
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  await t.go('#/X/作者', 1500);
  const names = [...$('.dir-sec').querySelectorAll('.dir-name')].map(n => n.textContent);
  const lastBai = names.map(n => n.startsWith('阿白')).lastIndexOf(true), firstBei = names.findIndex(n => n.startsWith('阿北'));
  t.ok(lastBai >= 0 && firstBei > lastBai, '「阿白…」全排在「阿北…」前面', [lastBai, firstBei]);
  t.ok(names.indexOf('Ada') >= 0 && names.indexOf('Ada') < names.indexOf('Alex'), 'Ada 排在 Alex 前面');
  const c = new Intl.Collator('zh-Hans-CN-u-co-pinyin', { sensitivity: 'base', numeric: true });
  const bad = names.findIndex((n, i) => i && c.compare(names[i - 1], n) > 0);
  t.eq(bad, -1, 'A 组里前后两个都是按拼音排好的', bad > 0 ? names.slice(bad - 1, bad + 1) : null);
  return t.done();
})()
