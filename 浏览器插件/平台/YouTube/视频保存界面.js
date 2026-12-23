(() => {
  "use strict";

  // YouTube 的保存按钮（YouTube这条线第 04 张后一半）。放在哪是第 02 张用户在小样里定的（2026-12-17，问答台 4d61 第 4、5 题都选 A）：
  // 一、视频页（/watch?v=）：标题下面右边那一排「分享」后面，和 YouTube 那几颗一样的灰圆钮，里面 himind 的圆箭头，不写字。
  //    那一排是 ytd-watch-metadata 里的 #top-level-buttons-computed，里面只有赞踩那一颗和分享（2026-12-17 真页面上看的），按钮跟在最后一项后面。
  // 二、Shorts（/shorts/<编号>）：右边那一列（reel-action-bar-view-model）「分享」下面，一样的灰圆钮，下面一行字写「himind」
  //    （那一列已经有一项叫「保存」，存进播放列表）。页面上只有一列，往下刷一条换的是地址和这一列里的东西（2026-12-17 真页面上看的），
  //    所以给哪一条照地址里的编号。
  // 首页、搜索结果、频道页的卡片上不放（第 01 张）。圆多大、底色、字的样子照旁边「分享」那一项现量（YouTube 跟着窗口大小、深浅色换），
  // 量不到用 视觉令牌.js 的 tonal…；深色时箭头圆换成白的。读数据、拼请求在 视频数据.js：点保存时要字幕得等播放器（最多十来秒），按钮先转圈。
  // 自动保存（第 06 张）：放上按钮就问一次 himind 开没开（设置「收集」页的「YouTube」，旧版 himind 没有这一项时当关着），
  // 同一条只自动存一回；Shorts 往下刷到一条放一回按钮，每条都问。
  const video = globalThis.HimindYouTubeVideo;
  const Button = globalThis.HimindSaveButton;
  const T = globalThis.HimindVisualTokens;
  const ROW = "ytd-watch-metadata #top-level-buttons-computed";
  const COLUMN = "reel-action-bar-view-model";
  // 分享那一项的说明：照界面语言写的，认几种常见的；都认不出时在 Shorts 上找「保存到播放列表」那一项（toggle-button-view-model）后面那一项
  const SHARE = /^(分享|Share|共有|공유|Compartir|Partager|Teilen|Condividi|Compartilhar|Поделиться)/i;
  const LABEL = "himind";

  const flow = globalThis.HimindSaveFlow.create({
    source: video.SOURCE,
    keyOf: (id) => id,
    prepare: async (id, action) => video.prepare(await video.ask(document, id, { captions: true }), id, action, location.href),
    pageUrl: () => video.pageUrl(location.href),
  });

  const shown = (element) => element.getClientRects().length > 0;
  const isMine = (element) => element.classList.contains("himind-save-button");

  /** 视频页那一排的分享：那一排最后一项（按钮自己不算） */
  function rowShare() {
    const row = [...document.querySelectorAll(ROW)].find(shown);
    const items = row ? [...row.children].filter((child) => !isMine(child)) : [];
    return items.at(-1) || null;
  }

  /** Shorts 那一列里分享那一项（这一列的一个孩子） */
  function columnShare() {
    const column = [...document.querySelectorAll(COLUMN)].find(shown);
    if (!column) return null;
    const items = [...column.children].filter((child) => !isMine(child));
    const said = (item) => item.querySelector("button")?.getAttribute("aria-label") || item.textContent.trim();
    const found = items.find((item) => SHARE.test(said(item)));
    if (found) return found;
    const save = items.findIndex((item) => item.tagName.toLowerCase() === "toggle-button-view-model");
    return save >= 0 ? items[save + 1] || null : null;
  }

  /** 该放按钮的地方：{ id, after（按钮紧跟在它后面）, column（是不是 Shorts 那一列） }；不是视频页、Shorts 是 null */
  function spot() {
    const direct = video.directOf(location.href);
    if (!direct) return null;
    const after = direct.shorts ? columnShare() : rowShare();
    return after ? { id: direct.id, after, column: direct.shorts } : null;
  }

  function put(button, name, value) {
    if (value && button.style.getPropertyValue(name) !== value) button.style.setProperty(name, value);
  }

  /** 照分享那一项现量：圆多大、底色；Shorts 还有那一项多高、字的样子、字离圆多远。深色时箭头圆换成白的、指上去的底换成白的 */
  function follow(button, place) {
    const dark = document.documentElement.hasAttribute("dark");
    Button.setTone(button, dark);
    const theirs = place.after.querySelector("button");
    if (!theirs) return;
    const disc = getComputedStyle(theirs);
    put(button, "--himind-box", disc.height);
    put(button, "--himind-fill", disc.backgroundColor);
    put(button, "--himind-fill-hover", dark ? T.tonalFillHoverDark : T.tonalFillHover);
    if (!place.column) {
      put(button, "--himind-margin", `0 0 0 ${getComputedStyle(place.after).marginLeft}`);
      return;
    }
    put(button, "--himind-margin", "0");
    put(button, "--himind-item-height", `${place.after.getBoundingClientRect().height}px`);
    const words = [...theirs.parentElement.children].find((child) => child !== theirs && child.textContent.trim());
    if (!words) return;
    const caption = getComputedStyle(words);
    put(button, "--himind-caption-font", caption.font);
    put(button, "--himind-caption-color", caption.color);
    put(button, "--himind-caption-gap", `${Math.max(0, words.getBoundingClientRect().top - theirs.getBoundingClientRect().bottom)}px`);
  }

  const fits = (button, place) => button.previousElementSibling === place.after && button.dataset.himindId === place.id
    && (button.dataset.label === LABEL) === place.column;

  let pending = false;
  function place() {
    pending = false;
    const wanted = spot();
    // 不在该在的地方的按钮（换了视频、刷到下一条、YouTube 重画了那一排）拿掉
    for (const button of Button.all()) {
      if (!wanted || !fits(button, wanted)) button.remove();
    }
    if (!wanted) return;
    let button = wanted.after.nextElementSibling;
    if (!button || !isMine(button) || !fits(button, wanted)) {
      button = flow.makeButton(wanted.id, { tonal: true, label: wanted.column ? LABEL : null });
      wanted.after.after(button);
      flow.autoSave(button);
    }
    follow(button, wanted);
  }

  // YouTube 换视频不重新载入页面（地址是自己改的，不发 popstate）：画那一排、刷到下一条都会改页面上的东西，有变化攒到下一帧放一次；
  // YouTube 换完一页还会发 yt-navigate-finish。深浅色换的是 <html> 上的 dark，窗口大小变了那一列的大小跟着变
  const schedule = () => {
    if (pending) return;
    pending = true;
    requestAnimationFrame(place);
  };
  new MutationObserver(schedule).observe(document.documentElement, { childList: true, subtree: true });
  new MutationObserver(schedule).observe(document.documentElement, { attributes: true, attributeFilter: ["dark"] });
  document.addEventListener("yt-navigate-finish", schedule);
  window.addEventListener("popstate", schedule);
  window.addEventListener("resize", schedule);
  schedule();
})();
