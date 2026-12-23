// 提示条平时停 4 秒就走。电脑忙时一句要好几秒才回，点完先核别的、再来看它，它已经走了（待定第 217 张）。
// 检查里让它停 15 秒，产品照旧 4 秒。跑检查.sh 的 ev 每一句前面都带着它（网页中途可能重开过），装过了就不再装
window.__toastsStay ??= (() => {
  const real = window.setTimeout;
  window.setTimeout = (run, ms, ...rest) => real.call(window, run, ms === 4000 ? 15000 : ms, ...rest);
  return true;
})();
