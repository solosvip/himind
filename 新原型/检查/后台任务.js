// 侧栏底部「AI 正在整理 / 抓取失败」：点开列出是哪几条（不直接跳去设置），点一条去看它；失败的能在这里重新抓取，抓完底部的「抓取失败」消失、右下角说一声
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const of = p => S.C.items.filter(i => i.proc === p);
  const run = of('running'), bad = of('failed');
  $('.sb-task').click(); await w(400);
  const labels = $$('.menu .menu-item .menu-label > span:first-child').map(x => x.textContent);
  t.ok(SH.st.ws !== '设置' && $('.menu'), '点侧栏底部的任务：弹出一个列表，不直接跳去设置');
  t.ok([...run, ...bad].every(it => labels.includes((it.title || it.text).split('\n')[0])), `列出每一条：${run.length} 条正在整理、${bad.length} 条抓取失败`, labels);
  // 点失败的那条：去看它
  $$('.menu .menu-item').find(b => b.textContent.includes('评论区抓取失败')).click(); await w(900);
  t.eq(SH.current(), bad[0].id, '点失败的那一条：打开它的详情');
  // 重新抓取
  $('.sb-task').click(); await w(400);
  $$('.menu .menu-item').find(b => b.textContent.includes('重新抓取')).click(); await w(300);
  t.eq(bad[0].proc, 'running', '点「重新抓取」：这条先变成正在整理');
  await w(1800);
  t.eq(bad[0].proc, 'done', '抓完：这条好了');
  t.ok(!$$('.sb-task-row').some(r => r.textContent.includes('抓取失败')), '侧栏底部不再写「抓取失败」');
  t.ok($$('.toast-msg').some(x => x.textContent === '重新抓取完成'), '右下角提示「重新抓取完成」');
  // 设置还能从这里去
  $('.sb-task').click(); await w(400);
  $$('.menu .menu-item').find(b => b.textContent.includes('本地处理设置')).click(); await w(900);
  t.eq(SH.st.ws, '设置', '菜单最下面「本地处理设置…」：去设置');
  return t.done();
})()
