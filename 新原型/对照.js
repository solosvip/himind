/* PROTOTYPE — 对照：切换窗口和桌面效果。选了什么记在这台电脑的浏览器里，刷新还在；
   地址里写 ?窗口=后台&桌面=深色 这种也行（截图检查用，不记）。 */
(function () {
  const { h, popover } = window.HM;
  const KEY = 'himind-对照';
  const OPT = {
    窗口: [['自动', '跟着系统'], ['前台', '前台'], ['后台', '后台']],
    桌面: [['粉蓝绿', '粉蓝绿'], ['蓝紫', '蓝紫'], ['暖橙', '暖橙'], ['深色', '深色']],
  };
  const DEF = { 窗口: '自动', 桌面: '粉蓝绿' };
  let saved = {};
  try { saved = JSON.parse(localStorage.getItem(KEY) || '{}'); } catch (e) { saved = {}; }
  const st = { ...DEF, ...saved };
  // 地址里写的只管这一次（检查截图用）：窗口=后台、桌面=深色，写中文的名字就行
  new URLSearchParams(location.search).forEach((v, k) => { const o = OPT[k] && OPT[k].find(([id, label]) => id === v || label === v); if (o) st[k] = o[0]; });

  function apply() {
    document.body.dataset.wall = st.桌面;
    SH.setActive();
    SH.relayout();
  }
  function set(k, v) { st[k] = v; saved[k] = v; localStorage.setItem(KEY, JSON.stringify(saved)); apply(); }

  function panel(anchor) {
    const row = k => h('div', { class: 'cmp-row' }, h('div', { class: 'cmp-k' }, k),
      h('div', { class: 'seg-plain' }, OPT[k].map(([v, label]) => h('button', { class: st[k] === v ? 'on' : '', onclick: e => { set(k, v); e.currentTarget.parentElement.querySelectorAll('button').forEach(b => b.classList.toggle('on', b === e.currentTarget)); } }, label))));
    popover(anchor, [h('div', { class: 'cmp-h' }, '对照'), Object.keys(OPT).map(row)], { width: 330, cls: 'cmp' });
  }

  window.COMPARE = {
    windowMode: () => st.窗口 === '自动' ? null : st.窗口,
    button: () => h('button', { class: 'btn-row', title: '对照：窗口、桌面', onclick: e => panel(e.currentTarget) }, icon('sliders', 'lg')),
  };
  document.addEventListener('DOMContentLoaded', () => requestAnimationFrame(apply));
})();
