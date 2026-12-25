(() => {
  "use strict";

  // 哔哩哔哩动态列表里每一条的保存按钮（哔哩哔哩这条线第 12 张，2026-12-24 用户选「放，和推特一样」）：动态首页、UP 主空间的「动态」里，
  // 每条底下「转发、评论、点赞」那一排的第四格，不用点进去就能存。那一排自己把几格两头分匀，多一格还是匀的。
  // 视频动态存成那条视频，图文、专栏、转发的存成图文；直播、番剧更新这些不放。只在单独打开的那条动态上存的，在 图文保存界面.js。
  // 列表里画出来的只有开头一截：点的时候才去要全文，要不到就说，不存半截（图文数据.js）。
  // 往下滚一直加新的：网页动一次对一遍，已经放好的只看一眼编号。
  const opus = globalThis.HimindBiliOpus;
  const Button = globalThis.HimindSaveButton;
  const flow = globalThis.HimindBiliSave;
  const ITEM = ".bili-dyn-item";
  const FOOT = ".bili-dyn-item__footer";

  let pending = false;

  function schedule() {
    if (pending) return;
    pending = true;
    requestAnimationFrame(place);
  }

  function place() {
    pending = false;
    if (opus.directOf(location.href)) return;
    const items = document.querySelectorAll(ITEM);
    if (items.length === 0) return;
    const ids = opus.feed(document);
    items.forEach((item, index) => {
      const foot = item.querySelector(FOOT);
      const mine = foot && Button.childOf(foot);
      const id = ids[index];
      // 网页拿下又放回来的，中间存过没有对一下
      if (mine && mine.dataset.himindId === id) return flow.sync(mine);
      mine?.remove();
      if (foot && id) foot.append(flow.makeButton(id, { foot: true }));
    });
  }

  new MutationObserver(schedule).observe(document.documentElement, { childList: true, subtree: true });
  schedule();
})();
