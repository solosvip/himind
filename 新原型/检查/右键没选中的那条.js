// 右键没选中的那条：选中不变（和访达、邮件一样），菜单里的操作只管这一条；它外面画一圈强调色的框表示「菜单说的是它」，菜单关掉框就没了。
// 原来右键会把它变成选中，菜单关了它还一直灰着，原来选中的那几条也丢了
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const rc = async el => { const r = el.getBoundingClientRect(); el.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 40, clientY: r.top + 20 })); await w(350); };
  const rowOf = id => $(`.list-scroll [data-id="${CSS.escape(id)}"]`);
  const ring = el => getComputedStyle(el, '::before').boxShadow;
  const item = label => $$('.menu .menu-item').find(b => b.textContent.includes(label));
  for (const n of ['X', '小红书']) {
    await t.nav(n, 1000);
    const [a, b] = [SH.order[1], SH.order[3]];
    rowOf(a).click(); await w(300);
    await rc(rowOf(b));
    t.eq([...S.sel.ids], [a], `${n}：右键没选中的那条，原来的选中不变`);
    t.ok(rowOf(b).classList.contains('ctx') && /\b2px\b/.test(ring(rowOf(b))) && !rowOf(b).classList.contains('sel'), `${n}：右键的那条外面一圈框，不变成选中的灰块`, ring(rowOf(b)));
    await rc(rowOf(b));
    t.ok(rowOf(b).classList.contains('ctx') && $$('.menu').length === 1, `${n}：同一条再点一次右键，框还在，菜单只有一个`);
    const star0 = S.item(a).starred, starB = S.item(b).starred;
    item(starB ? '取消标星' : '标星').click(); await w(500);
    t.ok(S.item(b).starred !== starB && S.item(a).starred === star0, `${n}：菜单里点「标星」只标右键的那条，选中的那条不动`);
    t.ok(!rowOf(b).classList.contains('ctx'), `${n}：菜单关了，框就没了`);
    await rc(rowOf(b)); await t.key('Escape', {}, 400, document);
    t.ok(!rowOf(b).classList.contains('ctx') && !$('.menu'), `${n}：按 Esc 关菜单，框也没了`);
    await rc(rowOf(a));
    t.ok(!rowOf(a).classList.contains('ctx'), `${n}：右键已经选中的那条不画框（菜单管的就是选中的）`);
    await t.key('Escape', {}, 300, document);
  }
  return t.done();
})()
