// 进知识库的窗口只用键盘就能走完，和 Mac 的弹出窗口一样：一打开焦点就在窗口里；↩ 是右下角的蓝色按钮（标签框里的回车是加标签）；
// Tab 只在窗口里面转，不跑到背后的工具栏上；三步窗口一样高，底下的按钮不跳（原来 731 → 481 → 655 上下跳）
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const sheet = () => $('.sheet'), inSheet = () => sheet().contains(document.activeElement);
  const step = () => $$('.ing-step').findIndex(s => s.classList.contains('on'));
  const foot = () => { const b = $$('.sheet-foot .btn').pop().getBoundingClientRect(); return [Math.round(sheet().getBoundingClientRect().height), Math.round(b.bottom), Math.round(b.right)]; };
  const key = (k, mods = {}) => t.key(k, mods, 0, document.activeElement);
  await t.nav('X', 1000);
  const id = SH.order.find(i => !S.item(i).kb); SH.open(id, { replace: true }); await w(400);
  await t.key('l', {}, 300);
  t.ok(inSheet(), '按 L 打开入库窗口：焦点就在窗口里');
  const h0 = foot(); await w(1000);
  t.eq(foot(), h0, '第 1 步（判断）出来：窗口高度、右下角按钮的位置都不变');
  // Tab 只在窗口里转
  const f = $$('.sheet button:not(:disabled), .sheet input').filter(x => x.offsetParent);
  f[f.length - 1].focus(); await key('Tab'); await w(100);
  t.eq(document.activeElement, f[0], '在最后一个按钮上按 Tab：回到窗口里第一个，不跑到背后的工具栏');
  await key('Tab', { shiftKey: true }); await w(100);
  t.eq(document.activeElement, f[f.length - 1], '在第一个上按 ⇧Tab：转到窗口里最后一个');
  // 标签框里打字回车是加标签，不是确认
  const tag = $('.sheet input.tag'); tag.focus(); tag.value = '长记忆';
  await key('Enter'); await w(300);
  t.ok(step() === 0 && $$('.sheet .tag.has-x').some(x => x.textContent.includes('长记忆')), '标签框里回车：加上这个标签，还在第 1 步');
  t.ok(document.activeElement.matches('.sheet input.tag'), '加完标签焦点还在标签框里，可以接着加');
  // 在这一步里改选项：原地换，不整块重新滑进来一次
  const anim = () => $$('.sheet-body *').flatMap(el => el.getAnimations()).length;
  $$('.sheet .seg-plain button:not(.on)')[0].click(); await w(30);
  t.eq(anim(), 0, '换条目类型：原地换，表单不整块重新滑进来');
  sheet().focus();
  await key('Enter'); await w(400);
  t.eq(step(), 1, '按 ↩：等于点「确认，开始编译」');
  t.eq(foot(), h0, '第 2 步（编译）：窗口一样高，按钮没跳');
  await w(2800);
  t.eq(step(), 2, '编译完到第 3 步（预览）');
  t.eq(foot(), h0, '第 3 步（预览）：窗口一样高，按钮没跳');
  t.ok(inSheet() || document.activeElement === document.body, '换步以后焦点没跑到窗口外面的东西上');
  await key('Enter'); await w(700);
  t.ok(!$('.sheet-wrap') && !!S.item(id).kb, '再按 ↩：入库完成，窗口关掉');
  return t.done();
})()
