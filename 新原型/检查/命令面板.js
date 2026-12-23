// ⌘K 命令面板：打地方的名字（或拼音首字母）回车是去那里——打「知识库」不会把开着的这条送进知识库；
// 对开着的这条做的事，组名写一次它的标题，每行只写做什么；进过知识库的那条写「查看知识库条目」，按 L 也是去看，不再入一遍
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const type = async q => { const i = $('.palette-input'); i.value = q; i.dispatchEvent(new Event('input')); await w(150); };
  const first = () => $('.palette-row.hi .palette-t').textContent;
  await t.nav('X', 1000);
  const it = S.item(SH.current()), title = (it.title || it.text).replace(/\n+/g, ' ');
  PALETTE.open(); await w(300);
  t.ok($$('.palette-h').some(x => x.textContent === title), '没打字时：开着的这条的标题当组名');
  t.ok($$('.palette-t').every(x => !x.textContent.includes(title.slice(0, 8))), '每一行只写做什么，不在每行重复这条的标题');
  for (const [q, want] of [['知识库', '知识库'], ['zsk', '知识库'], ['fzl', 'X 的废纸篓'], ['小红书', '小红书'], ['标星', '标星']]) {
    await type(q); t.eq(first(), want, `打「${q}」：第一行是「${want}」`);
  }
  await type('知识库'); await t.key('Enter', {}, 900, $('.palette-input'));
  t.eq(SH.st.ws, '知识库', '打「知识库」回车：去了知识库');
  t.ok(!$('.sheet-wrap'), '没有弹出「进知识库」的窗口');

  await t.nav('小红书', 1000); PALETTE.open(); await w(200); await type('fzl');
  t.eq(first(), '小红书的废纸篓', '在小红书里打 fzl：去小红书的废纸篓（中文后面不空格）');
  await t.key('Enter', {}, 900, $('.palette-input'));
  t.eq(t.scopeOn(), '废纸篓', '回车：到了小红书的废纸篓');

  // 进过知识库的那条
  await t.nav('X', 1000);
  const kb = S.C.items.find(i => i.source === 'tweet' && i.kb && !i.trashed);
  SH.open(kb.id, { replace: true }); await w(500);
  PALETTE.open(); await w(200);
  t.ok($$('.palette-t').some(x => x.textContent === '查看知识库条目') && !$$('.palette-t').some(x => x.textContent === '进知识库…'), '进过知识库的那条：面板里写「查看知识库条目」');
  await t.key('Escape', {}, 300, $('.palette-input'));
  await t.key('l', {}, 900);
  t.ok(SH.st.ws === '知识库' && SH.current() === kb.kb && !$('.sheet-wrap'), '进过知识库的那条按 L：直接去看它的知识库条目，不再弹入库窗口', [SH.st.ws, SH.current()]);
  return t.done();
})()
