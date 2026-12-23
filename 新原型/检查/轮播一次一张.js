// 地址：#/小红书?d=x01
// 小红书、Instagram 详情的图片轮播：触控板两指轻扫一次只换一张——抬手后系统接着送的惯性、手指慢慢拖得久一点，都不多翻，到最后一张也不绕回第一张；
// 惯性还没停又划一下（往前往后都算）照样换，不被吞掉；到头了按方向键停在那一张，两头的箭头按钮藏起来
(async () => {
  const t = 检查工具(), { $, w } = t;
  const at = () => (($('.detail-box .xd-count') || {}).textContent || '').trim();
  const ws = () => t.hash().split(/[/?]/)[1];
  const send = (dx, cancelable = true) => { const frame = $('.detail-box .xd-frame'); return frame && frame.dispatchEvent(new WheelEvent('wheel', { deltaX: dx, deltaY: 0, bubbles: true, cancelable })); };
  // 一次真实的轻扫：手指在板上约 0.1 秒，deltaX 由小变大；抬手后系统接着送越来越小的惯性（从 34 起每帧乘 0.95，送完约 1.4 秒）
  const finger = async (dir, cancelable = true) => { for (const dx of [2, 6, 12, 20, 28, 34]) { send(dir * dx, cancelable); await w(16); } };
  const coast = async (dir, n = Infinity, cancelable = true) => { let k = 0; for (let dx = 34; dx > .5 && k < n; dx *= .95, k++) { send(dir * dx, cancelable); await w(16); } };
  const flick = async (dir, cancelable = true) => { await finger(dir, cancelable); await coast(dir, Infinity, cancelable); await w(900); };   // 送完再等一会儿（也过了打开 0.7 秒算读过的时候）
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

  // 图片框横向划动永远自己吞掉：首尾和单图都不能漏给窗口；但框外正文仍要保留窗口的返回手势。
  // 每种边界都重建前后两边都有内容的历史，避免某一种失败导航影响下一种的断言。
  const historyAt = async id => {
    await t.nav('X', 800); await t.nav('小红书', 800); await t.nav('公众号', 800); await t.key('[', { metaKey: true }, 800);
    if (id) await open(id);
  };
  await historyAt('x01');
  t.ok(SH.canGo('back') && SH.canGo('forward'), '图片首尾两边都有可走的历史，才能防止划动漏给窗口', { back: SH.canGo('back'), forward: SH.canGo('forward') });
  await flick(-1);
  t.eq(ws(), '小红书', '第一张往回划连着惯性：图片框吞掉整次，不返回上一页');
  t.eq(at(), '1/4', '第一张往回划连着惯性：还停在 1/4');
  // Chrome 若本次划动第一下没有 preventDefault，后面的 wheel 都会变成 cancelable:false；图片框仍必须让窗口返回让开。
  await historyAt('x01');
  await flick(-1, false);
  t.eq(ws(), '小红书', 'Chrome 后续 wheel 不可取消时：第一张往回划也不返回上一页');
  t.eq(at(), '1/4', 'Chrome 后续 wheel 不可取消时：图片还停在 1/4');
  await historyAt('x01');
  for (let k = 0; k < 3; k++) await t.key('ArrowRight', {}, 120);
  t.eq(at(), '4/4', '准备最后一张，验证往后划不会前进到历史中的下一页');
  await flick(1);
  t.eq(ws(), '小红书', '最后一张往后划：图片框吞掉整次，不前进到下一页');
  t.eq(at(), '4/4', '最后一张往后划：还停在 4/4');

  const single = S.C.items.find(it => it.source === 'xhs' && it.images.length === 1);
  t.ok(!!single, '现有样例里有单图小红书笔记，能守住单图时也不漏给窗口');
  if (single) {
    await historyAt();
    SH.open(single.id, { replace: true }); await w(800);
    await flick(-1);
    t.eq(ws(), '小红书', '单图笔记往回划：图片框照样吞掉整次，不返回上一页');
    t.eq(SH.current(), single.id, '单图笔记往回划：仍打开原来那一条');
  }
  await historyAt('x01');
  await t.swipe($('.detail-box .xd-text'), -20, 10);
  t.eq(ws(), 'X', '正文区域横划：没有被图片框扩大拦截，照样返回上一页');
  return t.done();
})()
