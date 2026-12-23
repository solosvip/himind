// 地址：?没收过=Instagram,文件#/X
// 侧栏只列收过东西的来源：没收过的不出现（⌘K、搜索面板里也没有），收进第一条时那一行出现
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  t.ok(!t.sidebar().includes('Instagram') && !t.sidebar().includes('文件'), '没收过的 Instagram、文件不在侧栏里', t.sidebar());
  t.ok(!SH.navOrder().includes('Instagram'), '⌘ 数字键也跳过它们', SH.navOrder());

  await t.key('k', { metaKey: true }, 500);
  const inp = $('.palette input'); inp.value = 'Instagram'; inp.dispatchEvent(new Event('input', { bubbles: true })); await w(300);
  t.ok(!$$('.palette-row .palette-t').some(x => x.textContent === 'Instagram'), '⌘K 里搜不到没收过的来源');
  await t.key('Escape', {}, 300, inp);

  $('.sx-entry').click(); await w(450);
  $$('.sx-add').find(b => b.textContent === '来源').click(); await w(300);
  const srcs = $$('.sx-panel .palette-row .palette-t').map(x => x.textContent);
  t.ok(srcs.length > 0 && !srcs.includes('Instagram') && !srcs.includes('文件'), '搜索面板挑来源时也没有它们', srcs);
  await t.key('Escape', {}, 300, $('.sx-panel input'));

  S.addItems([{ id: 'ig-new', source: 'ins', author: Object.keys(S.C.insAuthors)[0], saved: '2026-10-18 12:30', title: '第一条 Instagram', text: '', images: [{ src: '', w: 4, h: 5 }],
    likes: 0, cats: [], read: false, starred: false, trashed: false, kb: null }]);
  await w(700);
  t.ok(t.sidebar().includes('Instagram'), '收进第一条 Instagram 帖子，侧栏里这一行出现', t.sidebar());
  t.eq(t.sidebar().slice(1), S.SOURCES.map(s => s.n).filter(n => t.sidebar().includes(n)), '出现在名单里该在的位置（侧栏顺序和来源名单一致）');
  return t.done();
})()
