(() => {
  "use strict";

  // 哔哩哔哩视频页的保存按钮（哔哩哔哩这条线第 03 张）。放在哪是用户在小样里定的（2026-12-23，问答台 20261223-003901-2e82 视频页选 A）：
  // 视频下面「点赞、投币、收藏、分享」那一排，跟在分享后面，圆箭头带「保存」两个字，和那四个一样大、一样的间距。
  // 格子多高多宽、图标格多大、字多大都照旁边现量（哔哩哔哩跟着窗口大小换）。按钮浮在那一组后面、不占排版位置：真页面上量过，
  // 那一组一变宽，哔哩哔哩缩窗时就把右边的「稿件举报」「记笔记」藏起来。窗口窄、右边那一组前面放不下带字的一格时只留图标。
  // 番剧、课程、直播的页面不放（那些不是 /video/ 的地址）。
  // 换视频不重新载入页面：按钮记着是哪一条，地址换了就换一颗。网页接管那一排以前不往里插东西（见 页面数据.js 的 ready）。
  // 读数据、拼请求在 视频数据.js，存在 保存.js（和封面上那些共用）。
  // 自动保存（第 10 张）：放上按钮就问一次 himind 开没开（设置「收集」页的「哔哩哔哩」），开着就存眼前这一条；同一个标签页里同一条只自动存一回。
  // 封面上路过的不自动存；自动连播换到下一条，按钮跟着换，那一条也存。
  const video = globalThis.HimindBiliVideo;
  const Button = globalThis.HimindSaveButton;
  const flow = globalThis.HimindBiliSave;
  const ROW = ".video-toolbar-left-main";
  const BAR = ".video-toolbar-container";
  /** 网页还没接管时隔多久再看；页面开了这么久还认不出接管的记号（哔哩哔哩换了写法）就照放 */
  const RETRY = 300;
  const PATIENCE = 12000;

  const isMine = (element) => element.classList.contains("himind-save-button");

  /** 该放按钮的地方：{ id, row, after（分享那一格，按钮紧跟在它后面） }；不是视频页、那一排还没画出来是 null */
  function spot() {
    const found = video.directOf(location.href);
    const row = found && document.querySelector(ROW);
    if (!row) return null;
    const cells = [...row.children].filter((child) => !isMine(child));
    const after = row.querySelector(".video-share-wrap")?.closest(`${ROW} > *`) || cells.at(-1);
    if (!after) return null;
    if (found.bvid) return { id: found.bvid, row, after };
    // 老的 av 号链接：BV 号问页面
    const reply = video.ask(document);
    return reply?.aid === found.aid && reply.bvid ? { id: reply.bvid, row, after } : null;
  }

  function put(button, name, value) {
    if (value && button.style.getPropertyValue(name) !== value) button.style.setProperty(name, value);
  }

  /** 带字的一格放得下吗：整条工具栏减去左右两组现在各占的宽（按钮是浮着的，不算在里面） */
  function room(row, need) {
    const bar = row.closest(BAR);
    const right = bar?.querySelector(".video-toolbar-right");
    if (!right) return true;
    const left = row.closest(".video-toolbar-left") || row;
    return bar.getBoundingClientRect().width - left.getBoundingClientRect().width - right.getBoundingClientRect().width >= need;
  }

  /** 照旁边现量：格子多高多宽、图标格多大、图标离字多远、字的样子 */
  function follow(button, place) {
    const cell = getComputedStyle(place.after);
    const { width, height } = place.after.getBoundingClientRect();
    // 浮着的按钮照那一组定位
    if (getComputedStyle(place.row).position === "static") place.row.style.position = "relative";
    put(button, "--himind-width", `${width}px`);
    put(button, "--himind-height", `${height}px`);
    put(button, "--himind-top", `${place.after.offsetTop}px`);
    const item = place.row.querySelector(".video-toolbar-left-item");
    const icon = item?.querySelector("svg");
    if (item) put(button, "--himind-font", getComputedStyle(item).font);
    if (icon) {
      put(button, "--himind-icon", `${icon.getBoundingClientRect().width}px`);
      put(button, "--himind-icon-gap", getComputedStyle(icon).marginRight);
    }
    button.toggleAttribute("data-bare", !room(place.row, width + (parseFloat(cell.marginRight) || 0)));
  }

  let pending = false;
  let retry = 0;
  let current = null; // 现在放着的那一颗和它的位置
  const schedule = () => {
    if (pending) return;
    pending = true;
    requestAnimationFrame(place);
  };
  // 窗口、工具栏、右边那一组、分享那一格的大小变了：重新量
  const resized = new ResizeObserver(() => {
    if (current?.button.isConnected) follow(current.button, current.place);
  });

  function place() {
    pending = false;
    const wanted = spot();
    // 不在该在的地方的按钮（换了视频、网页重画了那一排）拿掉
    for (const button of Button.all()) {
      if (button.dataset.place !== "row") continue; // 封面上那些归 封面保存界面.js 管
      if (!wanted || button.previousElementSibling !== wanted.after || button.dataset.himindId !== wanted.id) button.remove();
    }
    if (!wanted || (wanted.after.nextElementSibling && isMine(wanted.after.nextElementSibling))) return;
    // 弹幕一直在改页面，这里常被叫到：上面没事可做就走了，量尺寸只在新放按钮、大小变了时做
    if (video.ask(document)?.ready !== true && performance.now() < PATIENCE) {
      clearTimeout(retry);
      retry = setTimeout(schedule, RETRY);
      return;
    }
    const button = flow.makeButton(wanted.id, { row: true });
    wanted.after.after(button);
    flow.autoSave(button);
    current = { button, place: wanted };
    follow(button, wanted);
    resized.disconnect();
    for (const element of [wanted.row.closest(BAR), wanted.row.closest(BAR)?.querySelector(".video-toolbar-right"), wanted.after]) {
      if (element) resized.observe(element);
    }
  }

  new MutationObserver(schedule).observe(document.documentElement, { childList: true, subtree: true });
  window.addEventListener("popstate", schedule);
  window.addEventListener("resize", () => {
    if (current?.button.isConnected) follow(current.button, current.place);
    schedule();
  });
  schedule();
})();
