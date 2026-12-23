// 地址：#/小红书?d=x01
// 「一次划动」的切分只在 划动.js 写一份；窗口返回和图片轮播各自只声明有名字的手感选项。
(async () => {
  const t = 检查工具();
  const uses = HM.oneSwipe.uses || [];
  t.eq(HM.oneSwipe.rules, { quietAfterLastEvent: 160, tracksMomentumPeakAndLow: true }, '一次划动的 160ms 静止、峰值和低谷由共享小工具判断');
  t.eq(uses.map(({ name, restartDuringMomentum, cooldownAfterEnd }) => ({ name, restartDuringMomentum, cooldownAfterEnd })), [
    { name: '窗口返回', restartDuringMomentum: false, cooldownAfterEnd: 300 },
    { name: '图片轮播', restartDuringMomentum: true, cooldownAfterEnd: 0 }
  ], '窗口返回和图片轮播各自只创建一份共享切分器，并声明现有手感选项');
  t.ok(uses.every(({ beginsGesture, handlesWheel }) => beginsGesture && handlesWheel), '两个入口只把“谁接管”和各自动作交给共享切分器，切分本身不再分叉');
  return t.done();
})()
