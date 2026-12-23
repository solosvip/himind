// 设置 › 本地处理：数字和文字说的是一回事（「已处理 18,240 / 52,000 条」「还剩 33,760 条」，原来标签写「还没处理完的内容」、数字却是做完的条数，也没有千位逗号）；
// 语义搜索和本地语音识别都没打开时没有活可排：不给「现在开始」，只告诉去哪打开（原来照样列着活、能点「现在开始」）；下面的时间设置整组变灰、点不了（原来照样亮着能点）
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const txt = () => document.body.innerText;
  const st = window.HMSettings, keep = { semantic: st.semantic, semP: st.semP, asr: st.asr, asrP: st.asrP };
  Object.assign(st, { semantic: false, asr: false });
  await t.go('#/设置/本地处理', 1000);
  t.ok(txt().includes('没有要在本地处理的内容'), '两个本地模型都没打开：写明没有要处理的');
  t.ok(!$$('button').some(b => b.textContent === '现在开始'), '两个都没打开：没有「现在开始」');
  const when = () => $$('.set-group').find(g => g.textContent.includes('什么时候处理'));
  t.ok(when().inert && +getComputedStyle(when().querySelector('.set-card')).opacity < .6, '两个都没打开：「什么时候处理」整组变灰、点不了');
  const open = $$('button').find(b => b.textContent === '去打开');
  t.ok(open, '两个都没打开：有「去打开」');
  if (open) { open.click(); await w(900); t.eq(t.hash(), '#/设置/本地模型', '点「去打开」：到本地模型那一页'); }

  Object.assign(st, { semantic: true, semP: 100 });
  await t.go('#/设置/本地处理', 1000);
  const num = $('.q-num').textContent, sub = $('.q-card .set-desc').textContent;
  t.eq(num, '18,240 / 52,000 条', '打开语义搜索以后：大数字写已处理的条数，带千位逗号');
  t.ok($('.q-card .set-label').textContent === '已处理' && sub.startsWith('35% · 还剩 33,760 条'), '标签是「已处理」，下面写百分比和还剩多少条', [$('.q-card .set-label').textContent, sub]);
  t.ok(txt().includes('语义搜索要的索引') && !txt().includes('视频的文字稿'), '下面的说明只提打开了的那一个（语义搜索），不提没打开的语音识别');
  t.ok($$('button').some(b => b.textContent === '现在开始'), '有活可排时才有「现在开始」');
  t.ok(!when().inert && getComputedStyle(when().querySelector('.set-card')).opacity === '1', '有活可排时，「什么时候处理」照常能改');
  Object.assign(st, keep);
  return t.done();
})()
