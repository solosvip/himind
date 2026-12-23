// 说法统一：同一件事全应用一个叫法、一种写法。快捷键修饰键按 ⌃⌥⇧⌘ 的顺序（「⇧⌘↩」，原来写「⌘⇧↩」）；键帽里只放键，「或」「点按」写在键帽外面；
// 大小是「数字 空格 单位」（「5.6 GB」）；「GitHub 项目档案」中英文之间空一格；复制按钮都叫「复制路径给 AI」；评论时间都带「前」；
// 打开原网页的按钮都叫「打开原文 / 原帖」；设置里的滑杆叫「图片质量」（原来叫「压缩程度」，数字越大反而压得越少）；入库窗口不说「替换测试」这种行话
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  await t.nav('X', 1000);
  t.ok($('.tb-detail .cap-full').title.endsWith('⇧⌘↩'), '「铺满窗口阅读」的说明写 ⇧⌘↩', $('.tb-detail .cap-full').title);
  await t.key('?', {}, 600);
  const caps = $$('.keys kbd').map(k => k.textContent);
  t.ok(caps.includes('⇧⌘↩') && !caps.includes('⌘⇧↩'), '快捷键一览：铺满窗口阅读是 ⇧⌘↩');
  t.eq(caps.filter(c => /[一-鿿]/.test(c) && c !== '空格'), [], '键帽里只有键，没有「或」「按住…点」这样的字', caps.filter(c => /[一-鿿]/.test(c)));
  await t.key('Escape', {}, 400);
  const replies = S.C.items.flatMap(i => i.replies || []).map(r => r.time);
  const bare = replies.filter(x => !/前$/.test(x));
  t.eq(bare.length, 0, '推文评论的时间都写「…前」', bare.slice(0, 3));
  await t.key('a', { metaKey: true }, 600);
  t.ok($$('.detail-box .btn').some(b => b.textContent === '复制路径给 AI') && !$$('.detail-box .btn').some(b => b.textContent === '复制给 AI'), '多选时右边的按钮叫「复制路径给 AI」');
  await t.key('Escape', {}, 400);
  await t.nav('小红书', 1000);
  t.ok($$('.detail-box .xd-author .btn').some(b => b.textContent === '打开原文'), '小红书详情里的按钮叫「打开原文」（原来「打开原笔记」）');
  await t.go('#/设置/资料库', 1000);
  t.ok($$('.set-label').some(l => l.textContent === '图片质量') && !document.body.textContent.includes('压缩程度'), '设置 › 资料库：滑杆叫「图片质量」');
  await t.go('#/设置/本地模型', 1000);
  t.eq((document.body.innerText.match(/\d(GB|MB|KB)/g) || []), [], '设置 › 本地模型：大小写成「5.6 GB」，数字和单位之间空一格');
  await t.go('#/设置/备份', 1000);
  t.eq(document.body.innerText.match(/[）)」] ·/g), null, '设置 › 备份：「·」前面不是右括号（「NAS（SMB） · 」的括号自带半格空白，那一处的间距比别处宽一倍）');
  t.ok(S.K.types.includes('GitHub 项目档案') && S.K.dirs.includes('GitHub 项目'), '知识库：「GitHub 项目档案」「GitHub 项目」中英文之间空一格');
  await t.nav('X', 800);
  SH.open(SH.order.find(i => !S.item(i).kb), { replace: true }); await w(400);
  await t.key('l', {}, 1300);
  t.ok(!$('.sheet').textContent.includes('替换测试'), '入库窗口：标签的说明不说「替换测试」');
  return t.done();
})()
