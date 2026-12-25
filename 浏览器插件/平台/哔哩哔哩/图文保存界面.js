(() => {
  "use strict";

  // 哔哩哔哩动态、专栏页的保存按钮（哔哩哔哩这条线第 05 张；动态列表里的在 列表保存界面.js）。放在哪是用户在小样里定的（2026-12-23，问答台 20261223-003901-2e82）：
  // 右边竖着那一列（点赞、收藏、转发、评论，专栏多一个投币）正下方单独一张小方卡，和那一列一样宽、一样的底和圆角，图标下面写「保存」。
  // 窗口矮、下面会碰到「回顶部」那几颗时，放到那一列上面。
  // 老地址 t.bilibili.com/<编号> 上：图文动态、视频动态都放（视频动态存的就是那条视频，和视频页、封面上同一份），转发的动态连原动态一起存（第 11 张），直播这些不放。
  // 那一列网页还没接管时不往里插（见 页面数据.js 的 side）。这一页有了小方卡，普通网页那颗小圆钮就让开（HimindDotAway）。
  // 自动保存（第 10 张）和视频页一样：放上小方卡就问一次开没开，网页重画那一列、换个地址再开同一条都不再存。
  const video = globalThis.HimindBiliVideo;
  const opus = globalThis.HimindBiliOpus;
  const Button = globalThis.HimindSaveButton;
  const flow = globalThis.HimindBiliSave;
  const T = globalThis.HimindVisualTokens;
  const SIDE = ".side-toolbar";
  const FOOT = ".side-toolbar__bottom";
  /** 网页还没接管、动态还没画出来时隔多久再看；页面开了这么久还认不出接管的记号（哔哩哔哩换了写法）就照放 */
  const RETRY = 300;
  const PATIENCE = 12000;

  const onPage = opus.directOf(location.href);
  if (!onPage) return;

  let pending = false;
  let retry = 0;
  let current = null;
  let tellDot = null;
  // 那一列多高（专栏五格、动态四格，登录前后也会变）、窗口多高变了：重新看放得下放不下
  const resized = new ResizeObserver(fit);

  function schedule() {
    if (pending) return;
    pending = true;
    requestAnimationFrame(place);
  }

  function again() {
    clearTimeout(retry);
    retry = setTimeout(schedule, RETRY);
  }

  /** 下面放得下就在下面，会碰到底下那几颗就放到上面 */
  function fit() {
    const side = current?.isConnected && current.parentElement;
    if (!side) return;
    const foot = side.querySelector(FOOT)?.getBoundingClientRect();
    const limit = foot?.height ? foot.top : innerHeight;
    current.toggleAttribute("data-above", side.getBoundingClientRect().bottom + T.cardRoom > limit);
  }

  function place() {
    pending = false;
    const side = document.querySelector(SIDE);
    const id = side && opus.idHere(document, location.href);
    const mine = side && Button.childOf(side);
    if (mine && mine.dataset.himindId === id) return;
    mine?.remove();
    current = null;
    if (!id) {
      // 老地址上动态比那一列画得晚：开头这一阵隔一会儿再看
      if (performance.now() < PATIENCE) again();
      return tellDot?.(false);
    }
    if (video.ask(document)?.side !== true && performance.now() < PATIENCE) return again();
    if (getComputedStyle(side).position === "static") side.style.position = "relative";
    current = flow.makeButton(id, { card: true });
    side.append(current);
    flow.autoSave(current);
    fit();
    resized.disconnect();
    resized.observe(side);
    tellDot?.(true);
  }

  /** 小圆钮来问：这一页有没有小方卡，有了、没了都告诉它 */
  globalThis.HimindDotAway = Object.freeze({
    watch(changed) {
      tellDot = changed;
      changed(Boolean(current));
    },
  });

  new MutationObserver(schedule).observe(document.documentElement, { childList: true, subtree: true });
  window.addEventListener("resize", fit);
  schedule();
})();
