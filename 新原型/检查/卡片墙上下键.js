// 卡片墙（小红书、抖音这种几栏错开排的）上 ↑ ↓ 按眼睛看到的走：去正下方、正上方那张，不跳到旁边一栏；J K 照旧按时间一条一条走
(async () => {
  const t = 检查工具(), { w } = t;
  for (const n of ['小红书', '抖音']) {
    await t.nav(n, 1000);
    if (!SH.current()) { SH.open(SH.order[0]); await w(600); }
    const box = () => SH.rowEl(SH.current()).getBoundingClientRect(), y = () => box().top + SH.listScroll.scrollTop;
    const x0 = Math.round(box().left), bad = [];
    for (let i = 0; i < 3; i++) {
      const y0 = y(), was = SH.current();
      await t.key('ArrowDown', {}, 450);
      if (SH.current() === was || Math.round(box().left) !== x0 || y() <= y0) bad.push(`第 ${i + 1} 下：${Math.round(box().left)},${Math.round(y())}`);
    }
    t.ok(!bad.length, `${n}：按 3 次 ↓，每次都去同一栏正下方那张`, bad);
    const y1 = y(); await t.key('ArrowUp', {}, 450);
    t.ok(Math.round(box().left) === x0 && y() < y1, `${n}：按 ↑ 回到同一栏上面那张`);
    const i0 = SH.order.indexOf(SH.current()); await t.key('j', {}, 450);
    t.eq(SH.order.indexOf(SH.current()), i0 + 1, `${n}：按 J 照旧是按时间的下一条`);
  }
  return t.done();
})()
