// 来源名字拼进句子时，中文和英文字母之间空一格（「在 Reddit 里搜」），数字不管（「10月17日」照旧不空）
(async () => {
  const t = 检查工具(), { $, w } = t;
  for (const [s, want] of [['在Reddit里搜', '在 Reddit 里搜'], ['X的废纸篓', 'X 的废纸篓'], ['小红书的废纸篓', '小红书的废纸篓'], ['会用浏览器打开YouTube主页', '会用浏览器打开 YouTube 主页'], ['10月17日', '10月17日'], ['AI 工具', 'AI 工具']])
    t.eq(HM.pangu(s), want, `「${s}」写成「${want}」`);
  await t.nav('Reddit', 1000);
  HM.search.openHere(); await w(500);
  t.eq($('.sp-input, .search-panel input, input[placeholder*="Reddit"]').placeholder, '在 Reddit 里搜', '在 Reddit 里按 ⌘F：框里写「在 Reddit 里搜」');
  return t.done();
})()
