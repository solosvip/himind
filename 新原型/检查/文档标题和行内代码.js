// 地址：#/文件?d=fl07
// MD 文件详情：文档标题用长文的大标题，比文里的小节标题大一级（原来两个都是 22，分不出层级）；
// 正文里的行内代码看得清，和正文差不多大（原来 12，正文 17）
(async () => {
  const t = 检查工具(), { $, w } = t;
  await w(800);
  const px = el => parseFloat(getComputedStyle(el).fontSize);
  const title = $('.detail-box .fl-title'), h2 = $('.detail-box .entry h2'), code = $('.detail-box .entry p code'), body = code && code.parentElement;
  t.ok(title && h2 && px(title) - px(h2) >= 6, '文档标题比小节标题大一级（至少大 6）', title && h2 && [px(title), px(h2)]);
  t.ok(code && px(code) >= 15 && px(code) < px(body), '行内代码不小于 15、比正文略小', code && [px(code), px(body)]);
  const cr = code.getBoundingClientRect();
  t.ok(cr.height <= 30, '行内代码的底色不把行撑高（不超过 30）', cr.height);
  return t.done();
})()
