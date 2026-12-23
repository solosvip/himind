// 只给检查用：跑检查.sh 把它放进检查用的插件副本，每一页最早就跑（在页面那一层，不在插件那一层）；正式的插件里没有。
// 提示条说过的每一句、保存按钮变过的每一个样子，照先后记着，检查问的是「出现过没有」。
// 电脑忙时一句命令要好几秒才回，「正在保存」只显示一两秒，去看时已经换成「已保存」，再等多久也等不到（2026-12-23 #669 的 CI）。
(() => {
  "use strict";
  const said = [];
  const states = [];
  const answered = new Map(); // 第几问 → 认的是 said 里第几句
  let next = 0; // said 里从第几句起还没认过

  new MutationObserver((changes) => {
    if (changes.some((one) => one.type === "childList" && one.target.id === "himind-toast")) {
      said.push(document.getElementById("himind-toast").textContent);
    }
    for (const one of changes) if (one.type === "attributes") states.push(one.target.dataset.state);
  }).observe(document, { subtree: true, childList: true, attributes: true, attributeFilter: ["data-state"] });

  globalThis.himindSeen = {
    said,
    states,
    // 说过带这几个字的一句没有。认过的不再认：同一页上又问同样的话，要真的又说了一回。
    // ask 是第几问：电脑忙时回话会丢，同一问重来一次，答案不变
    heard(ask, words) {
      if (!answered.has(ask)) {
        const at = said.findIndex((one, index) => index >= next && one.includes(words));
        if (at < 0) return false;
        answered.set(ask, at);
        next = at + 1;
      }
      return true;
    },
  };
})();
