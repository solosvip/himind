(() => {
  "use strict";

  // 抖音作品的保存按钮（抖音这条线第 02 张）：放在哪是第 01 张用户在小样里定的（选了 A）：
  // 一、视频右边那一竖列（推荐往下刷、精选和搜索点开的那一层、作者主页点开的那一层）：放在分享下面，图标下面写「保存」；
  //    给哪一条照页面上当前在放的那一条（抖音自己标着 data-e2e="feed-active-video"，作品编号写在 data-e2e-vid，
  //    2026-12-17 在抖音自己的页面代码里核对的），往下刷一条，按钮跟着换到新的那一条。
  // 二、直接打开的作品页（/video/<编号>）：视频下面那一横排（点赞、评论、收藏、分享）的最后，图标右边写「保存」。
  // 三、直接打开的图文作品页（/note/<编号>，第 06 张）：图片框里右边那一竖列（和推荐里一样），放在分享下面、图标下面写「保存」。
  //    这一页「当前在放」的标记在右边相关推荐那一栏上、不包着那一列（2026-12-17 真页面上看的），所以照图文那一块（note-detail）找那一列。
  // 外观（黑底上的白圆黑箭头、带字的两种摆法）在 通用/保存按钮.js，数在 通用/视觉令牌.js；保存流程用通用的那一套，读数据、拼请求在 作品数据.js。
  // 页面没拿到这一条的数据（被删、要登录、要验证、插件装上前就打开的页面）照放，点了说清原因。
  // 自动保存（第 04 张）：放上按钮就问一次 himind 开没开（现在 himind 还没有抖音这个开关，总是关着），同一条只自动存一回。
  const aweme = globalThis.HimindDouyinAweme;
  const Button = globalThis.HimindSaveButton;
  const T = globalThis.HimindVisualTokens;
  const ACTIVE = '[data-e2e="feed-active-video"][data-e2e-vid]';
  const COLUMN_SHARE = '[data-e2e="video-player-share"]';
  const COLUMN_MARK = '[data-e2e="feed-comment-icon"]';
  const ROW_SHARE = '[data-e2e="video-share-icon-container"]';
  const NOTE = '[data-e2e="note-detail"]';

  const flow = globalThis.HimindSaveFlow.create({
    source: aweme.SOURCE,
    keyOf: (id) => id,
    prepare: (id, action) => aweme.prepare(aweme.ask(document, id), id, action, location.href),
    pageUrl: () => aweme.pageUrl(location.href),
  });

  /** 当前在放的那一条右边那一列里分享那一项（这一列的一个孩子）；没有是 null */
  function columnShare(box) {
    const share = box.querySelector(COLUMN_SHARE);
    let column = share?.parentElement;
    while (column && column !== box && !column.querySelector(COLUMN_MARK)) column = column.parentElement;
    if (!share || !column || column === box) return null;
    return [...column.children].find((child) => child.contains(share)) || null;
  }

  /** 该放按钮的地方：{ id, after（按钮紧跟在它后面）, caption } */
  function spots() {
    const found = [];
    const direct = aweme.directOf(location.href);
    const row = direct?.kind === "video" ? document.querySelector(ROW_SHARE) : null;
    if (row) found.push({ id: direct.id, after: row, caption: "after" });
    const note = direct?.kind === "note" ? document.querySelector(NOTE) : null;
    const noteShare = note ? columnShare(note) : null;
    if (noteShare) found.push({ id: direct.id, after: noteShare, caption: "below" });
    for (const box of document.querySelectorAll(ACTIVE)) {
      const id = box.getAttribute("data-e2e-vid");
      // 直接打开的作品页已经在那一横排（图文页在图片框那一列）放了这一条的，不再放第二个
      if (!aweme.ID.test(id) || ((row || noteShare) && id === direct.id)) continue;
      const share = columnShare(box);
      if (share) found.push({ id, after: share, caption: "below" });
    }
    return found;
  }

  /** 竖列那一项跟着抖音那一列的大小：窗口矮时抖音换成小一号的那一列（数字的字号变小），按钮跟着换小一号的（数在 视觉令牌.js 的 columnCompact…） */
  function follow(button, share) {
    const count = [...share.querySelectorAll("*")].find((one) => !one.children.length && one.textContent.trim());
    const size = count ? parseFloat(getComputedStyle(count).fontSize) : NaN;
    const compact = Number.isFinite(size) && size > 0 && size < T.columnCaptionSize;
    if (compact !== (button.dataset.compact !== undefined)) button.toggleAttribute("data-compact", compact);
  }

  const fits = (button, spot) => button.previousElementSibling === spot.after && button.dataset.himindId === spot.id
    && button.dataset.caption === spot.caption;

  let pending = false;
  function place() {
    pending = false;
    const wanted = spots();
    // 不在该在的地方的按钮（往下刷换了一条、关掉了那一层、页面重画了那一列）拿掉
    for (const button of Button.all()) {
      if (!wanted.some((spot) => fits(button, spot))) button.remove();
    }
    for (const spot of wanted) {
      let button = spot.after.nextElementSibling;
      if (!button || !fits(button, spot)) {
        button = flow.makeButton(spot.id, { dark: true, caption: spot.caption });
        spot.after.after(button);
        flow.autoSave(button);
      }
      if (spot.caption === "below") follow(button, spot.after);
    }
  }

  // 抖音自己的脚本画那一层、往下刷换一条（换的是 data-e2e 那个标记）、重画那一列都在整页里：有变化攒到下一帧放一次
  const schedule = () => {
    if (pending) return;
    pending = true;
    requestAnimationFrame(place);
  };
  new MutationObserver(schedule).observe(document.documentElement, {
    childList: true, subtree: true, attributes: true, attributeFilter: ["data-e2e", "data-e2e-vid"],
  });
  window.addEventListener("popstate", schedule);
  // 抖音换小一号的那一列是跟着窗口大小来的，页面上的东西不一定变：窗口变了也对一下
  window.addEventListener("resize", schedule);
  schedule();
})();
