(() => {
  "use strict";

  // 小红书笔记的保存按钮（小红书这条线第 02 张）：放在笔记右栏底下那一排（点赞、收藏、评论、分享）的最后、分享后面
  // （2026-12-16 用户在小样里定的，见第 01 张「定了的」；摆法在 通用/保存按钮.js 的 tight，数在 通用/视觉令牌.js）。
  // 只管「放在哪、给哪篇」：从发现页、搜索、作者主页点开的那一层是页面换了网址、不重新载入，换一篇就换一个按钮，关掉那一层按钮跟着没了；
  // 直接打开的笔记页长得一样（都是盖在发现页上的那一层）。按钮外观、保存流程用通用的那一套，读数据、拼请求在 笔记数据.js。
  // 视频笔记（第 06 张）和图文一样放（那一层底下是同一排）；页面里没有这一篇的数据（被删、要登录、要验证）照放，点了说清原因。
  // 自动保存（第 04 张）：设置里开着小红书自动保存，放上按钮就存一次；同一个标签页里同一篇只自动存一回（通用的那一套记着），
  // 来回点开、那一排重画不重复存。
  const note = globalThis.HimindXhsNote;
  const Button = globalThis.HimindSaveButton;
  const CONTAINER = "#noteContainer";
  const ROW = ".interact-container .buttons";

  const flow = globalThis.HimindSaveFlow.create({
    source: note.SOURCE,
    keyOf: (id) => id,
    prepare: (id, action) => note.prepare(note.ask(document, id), id, action, location.href),
    pageUrl: () => note.pageUrl(location.href),
  });

  /** 看得见的那一排（页面里可能另有藏着的一份） */
  function row() {
    const container = document.querySelector(CONTAINER);
    if (!container) return null;
    return [...container.querySelectorAll(ROW)].find((one) => one.getBoundingClientRect().width > 0) || null;
  }

  let pending = false;
  function place() {
    pending = false;
    const id = note.noteIdOf(location.href);
    const bar = id ? row() : null;
    // 不是这一篇的按钮（换了一篇、关掉了那一层）拿掉
    for (const button of Button.all()) {
      if (button.parentElement !== bar || button.dataset.himindId !== id) button.remove();
    }
    if (!bar || Button.childOf(bar)) return;
    const button = flow.makeButton(id, { large: true, tight: true });
    bar.append(button);
    flow.autoSave(button);
  }

  // 小红书自己的脚本画那一层、换一篇、重画那一排都在整页里：有变化攒到下一帧放一次
  const schedule = () => {
    if (pending) return;
    pending = true;
    requestAnimationFrame(place);
  };
  new MutationObserver(schedule).observe(document.documentElement, { childList: true, subtree: true });
  window.addEventListener("popstate", schedule);
  schedule();
})();
