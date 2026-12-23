// 地址：#/小红书?d=x01
// 小红书、Instagram 详情的图片轮播：触控板两指轻扫一次只换一张——抬手后系统接着送的惯性、手指慢慢拖得久一点，都不多翻，到最后一张也不绕回第一张；
// 惯性还没停又划一下（往前往后都算）照样换，不被吞掉；到头了按方向键停在那一张，两头的箭头按钮藏起来
(async () => {
  const t = 检查工具(), { $, w } = t;
  const at = () => (($('.detail-box .xd-count') || {}).textContent || '').trim();
  const send = dx => $('.detail-box .xd-frame').dispatchEvent(new WheelEvent('wheel', { deltaX: dx, deltaY: 0, bubbles: true, cancelable: true }));
  // 一次真实的轻扫：手指在板上约 0.1 秒，deltaX 由小变大；抬手后系统接着送越来越小的惯性（从 34 起每帧乘 0.95，送完约 1.4 秒）
  const finger = async dir => { for (const dx of [2, 6, 12, 20, 28, 34]) { send(dir * dx); await w(16); } };
  const coast = async (dir, n = Infinity) => { let k = 0; for (let dx = 34; dx > .5 && k < n; dx *= .95, k++) { send(dir * dx); await w(16); } };
  const flick = async dir => { await finger(dir); await coast(dir); await w(900); };   // 送完再等一会儿（也过了打开 0.7 秒算读过的时候）
  const open = async id => { await t.go(`#/小红书?d=${id}`, 1300); };
  const navHidden = side => { const b = $(`.detail-box .xd-nav.${side}`); return !b || getComputedStyle(b).display === 'none'; };

  t.eq(at(), '1/4', '打开四张图的笔记，停在第一张');
  await flick(1);
  t.eq(at(), '2/4', '四张图：往后轻扫一次，只换到第二张（抬手后的惯性不多翻）');
  await flick(1);
  t.eq(at(), '3/4', '再轻扫一次，第三张');
  await flick(-1);
  t.eq(at(), '2/4', '往前轻扫一次，回到第二张');

  await open('x03');   // 五张图
  for (let k = 0; k < 50; k++) { send(6); await w(16); }
  await w(900);
  t.eq(at(), '2/5', '手指慢慢拖 0.8 秒（还是一次划动）：也只换一张');
  await finger(1); await coast(1, 12); await finger(1); await coast(1); await w(900);
  t.eq(at(), '4/5', '惯性还没停又往后划一下：这一下也算，再换一张，不被吞掉');
  await finger(1); await coast(1, 12);
  t.eq(at(), '5/5', '往后划到最后一张');
  await finger(-1); await coast(-1); await w(900);
  t.eq(at(), '4/5', '惯性还没停马上往回划：回到第四张');

  await open('x02');   // 两张图：先用方向键走一遍两头，再轻扫
  t.ok(navHidden('l') && !navHidden('r'), '第一张：左边的箭头藏起来，右边的在');
  await t.key('ArrowLeft');
  t.eq(at(), '1/2', '第一张按 ←：不绕到最后一张');
  await t.key('ArrowRight');
  t.eq(at(), '2/2', '按 →：第二张');
  t.ok(!navHidden('l') && navHidden('r'), '最后一张：右边的箭头藏起来，左边的在');
  await t.key('ArrowRight');
  t.eq(at(), '2/2', '最后一张按 →：不绕回第一张');
  await t.key('ArrowLeft');
  t.eq(at(), '1/2', '按 ←：回到第一张');
  await flick(1);
  t.eq(at(), '2/2', '两张图：往后轻扫一次到第二张，不自己滑回第一张');
  await flick(1);
  t.eq(at(), '2/2', '最后一张再往后轻扫：停在最后一张，不绕回第一张');
  return t.done();
})()
