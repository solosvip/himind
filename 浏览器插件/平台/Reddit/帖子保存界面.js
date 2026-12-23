(() => {
  "use strict";

  // Reddit 帖子的保存按钮（Reddit这条线第 02 张）。放在哪是第 01 张用户在小样里定的（2026-12-17，问答台 628f 选了 B）：
  // 帖子下面那一排「Share」后面，himind 自己的圆钮（黑圆白箭头），不带底色、不写字，指上去淡蓝圆底，写「保存到 himind」。
  // 帖子页那一篇、版块和首页列表里每一篇各放一个，管自己那一篇。
  // 那一排在 shreddit-post 的 shadow 里：分享是 slot[name=share-button] 里自带的那颗，按钮插在这个槽后面（往槽里塞东西会把分享顶掉；
  // 2026-12-17 真页面上看的，项目测试文件/Reddit调研/插件读页面要点.md）。shadow 里吃不到网页上的样式表，先 adopt 把按钮的样式放进去。
  // 那一排每颗隔 12 是它自己的间距，按钮不另留边。Reddit 深色时箭头圆换成白的。
  // 读数据、拼请求在 帖子数据.js；页面上的字被翻译插件换掉以前的原文在 原文记录.js。
  // 自动保存（第 05 张）：帖子页那一篇放上按钮时问一次 himind 开没开（设置「收集」页的「Reddit」，旧版 himind 没有这一项时当关着），
  // 列表里的不自动存。
  const data = globalThis.HimindRedditPost;
  const Button = globalThis.HimindSaveButton;
  const ROW = "[aria-label='Actions available for this post'], .shreddit-post-container";
  const SHARE = "slot[name='share-button']";

  const flow = globalThis.HimindSaveFlow.create({
    source: data.SOURCE,
    keyOf: (id) => id,
    prepare: (id, action) => data.prepare(document, id, action, location.href),
    pageUrl: () => data.pageUrl(location.href),
  });

  const watched = new WeakSet();
  let pending = false;
  let retry = 0;

  /** Reddit 是不是深色：照页面底色的亮度（Reddit 换深浅色换的是整页的底） */
  function dark() {
    for (const element of [document.body, document.documentElement]) {
      const color = element && getComputedStyle(element).backgroundColor.match(/[\d.]+/g)?.map(Number);
      if (!color || (color.length > 3 && color[3] === 0)) continue;
      const [red, green, blue] = color;
      return 0.2126 * red + 0.7152 * green + 0.0722 * blue < 128;
    }
    return false;
  }

  /** 一篇帖子的那一排里分享那个槽；那一排还没画出来是 null */
  function shareOf(post) {
    const root = post.shadowRoot;
    const row = root?.querySelector(ROW);
    return row?.querySelector(`:scope > ${SHARE}`) ?? null;
  }

  function place() {
    pending = false;
    const direct = data.directOf(location.href);
    const tone = dark();
    let missing = false;
    for (const post of document.querySelectorAll("shreddit-post[id^='t3_']")) {
      const id = post.id.slice(3);
      if (!data.ID.test(id)) continue;
      const share = shareOf(post);
      if (!share) {
        missing = true;
        continue;
      }
      const root = post.shadowRoot;
      Button.adopt(root);
      // Reddit 重画那一排不经过整页：它的 shadow 里有变化也放一次
      if (!watched.has(root)) {
        watched.add(root);
        new MutationObserver(schedule).observe(root, { childList: true, subtree: true });
      }
      let button = share.nextElementSibling;
      if (!button?.classList.contains("himind-save-button") || button.dataset.himindId !== id) {
        root.querySelectorAll(".himind-save-button").forEach((old) => old.remove());
        button = flow.makeButton(id, { round: true, dark: tone });
        share.after(button);
        if (id === direct) flow.autoSave(button);
      }
      Button.setTone(button, tone);
    }
    // 帖子的 shadow 是它自己画的，整页可能不再有变化：还有没画出那一排的，过一会儿再看（最多看十回）
    if (missing && retry < 10) {
      retry += 1;
      setTimeout(schedule, 500);
    } else if (!missing) {
      retry = 0;
    }
  }

  // Reddit 点开帖子、换页、往下刷都不重新载入页面：整页有变化攒到下一帧放一次
  function schedule() {
    if (pending) return;
    pending = true;
    requestAnimationFrame(place);
  }
  new MutationObserver(schedule).observe(document.documentElement, { childList: true, subtree: true });
  // 深浅色换的是整页的底：<html>、<body> 上的类名、样式变了也放一次
  for (const element of [document.documentElement, document.body].filter(Boolean)) {
    new MutationObserver(schedule).observe(element, { attributes: true, attributeFilter: ["class", "style"] });
  }
  window.addEventListener("popstate", schedule);
  schedule();
})();
