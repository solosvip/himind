// 侧栏和工具栏上的条数跟着内容变：新收进来、移进废纸篓、撤销，各处的数字一起变；数字不写千位逗号
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const cat = S.C.categories[0];
  const row = k => ($(`.sb .scope-row[data-key="${k}"] .scope-count`) || {}).textContent;
  const unread = n => ($(`.sb-nav .sb-row[data-ws="${n}"] .sb-count`) || {}).textContent;
  await t.go('#/X/分类/' + cat.id, 1000);
  const n0 = { all: +row(''), cat: +row('分类/' + cat.id), trash: +row('废纸篓'), unread: +unread('X') };

  S.addItems([{ id: 'cn1', source: 'tweet', author: 'design_meow', saved: '2026-10-18 12:30', published: '2026-10-18 12:30', text: '新来的一条', images: [],
    stats: { reply: 0, repost: 0, like: 0, view: '0' }, cats: [cat.id], read: false, starred: false, trashed: false, thread: [], replies: [], kb: null }]);
  await w(400);
  t.eq([+row(''), +row('分类/' + cat.id), +unread('X')], [n0.all + 1, n0.cat + 1, n0.unread + 1], '收进一条带这个分类的未读推文：全部、分类、侧栏未读数各加 1');
  t.eq(t.count(), String(n0.cat + 1), '工具栏上分类的条数也加 1');

  S.setTrash(['cn1'], true); await w(400);
  t.eq([+row(''), +row('分类/' + cat.id), +row('废纸篓'), +unread('X')], [n0.all, n0.cat, n0.trash + 1, n0.unread], '移进废纸篓：全部、分类、未读数减回去，废纸篓加 1');
  S.undo(); await w(400);
  t.eq([+row(''), +row('分类/' + cat.id), +row('废纸篓')], [n0.all + 1, n0.cat + 1, n0.trash], '撤销：数字都回来');

  t.ok(!/\d,\d{3}/.test($('.sb').innerText), '侧栏的数字不写千位逗号');
  t.ok(!/\d,\d{3}/.test(t.count()), '工具栏的条数不写千位逗号', t.count());
  return t.done();
})()
