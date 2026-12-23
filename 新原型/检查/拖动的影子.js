// 拖动排序时浮起来的那一行用「拖动中」的影子，和拖卡片一样（原来用的是弹出层的影子）
(async () => {
  const t = 检查工具(), { $ } = t;
  await t.nav('X', 800);
  const lift = document.createElement('div'), ref = document.createElement('div');
  lift.className = 'sort-lift'; ref.style.boxShadow = 'var(--sh-drag)';
  $('.sb').append(lift, ref);
  t.eq(getComputedStyle(lift).boxShadow, getComputedStyle(ref).boxShadow, '拖动排序浮起来的那行：用「拖动中」的影子');
  lift.remove(); ref.remove();
  return t.done();
})()
