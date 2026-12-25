(() => {
  "use strict";

  // Instagram 的保存按钮（Instagram这条线第 05 张）：放在哪是用户在小样里定的（2026-12-24，问答台 20261224-234728-9597）：
  // 一、首页每一条、点开的帖子、单独的帖子页：那一排（赞、评论、转发、分享……书签）里挨着书签的左边，和那几颗一样的线条图标；
  // 二、短视频整屏上下刷：右边那一列，书签的上面；
  // 三、作者主页这类一格一格的：鼠标停在格子上，左上角出一颗白圆，存过的一直显示蓝勾。
  // 那一排认样子，不认网页的类名（常换）：一个矮的 section 里横着排了三颗以上 24 的图标，书签是最右边那颗；评论右边那颗 12 的「赞」不算。
  // 是哪一条：首页照这一条里带着编号的链接，点开的、单独的、整屏的照网址。快拍、精选不放；广告、认不出编号的不放。
  // 按钮浮在那一排上面、不占它的位置（那一排是网格，多一格会把书签挤到下一行）；整屏那一列要占位置，书签往下让。
  // 打开就存（第 06 张）：himind 设置里开着，点开的、单独打开的、整屏刷到的每一条不用点就存；首页刷过去的、格子不存。
  // 刚打开时评论常常还在路上，等它到了再存，最多等 PATIENCE；整屏短视频的评论不显示出来，不等。
  // 外观在 通用/保存按钮.js（outline、cover），数在 通用/视觉令牌.js；读数据、拼请求在 帖子数据.js。
  const post = globalThis.HimindInsPost;
  const { codeOf } = globalThis.HimindInsCode;
  const Button = globalThis.HimindSaveButton;
  const T = globalThis.HimindVisualTokens;
  const LINKS = 'a[href*="/p/"], a[href*="/reel/"], a[href*="/reels/"]';
  const DIALOG = '[role="dialog"]';
  const MARK_NAME = /^(收藏|取消收藏|移除|儲存|保存|save|unsave|remove)$/i;
  const MARK_SHAPE = 'polygon[points^="20 21 12 13.44"]';
  const BAR_HEIGHT = 90;
  const COLUMN_WIDTH = 120;
  const TILE = 100;
  const PATIENCE = 4000;
  const AGAIN = 250;

  const flow = globalThis.HimindSaveFlow.create({
    source: post.SOURCE,
    keyOf: (code) => code,
    prepare: (code, action) => post.prepare(post.ask(document, code), code, action, location.href),
    pageUrl: () => post.pageUrl(location.href),
  });

  const box = (element) => element.getBoundingClientRect();
  const near = (a, b, most = 1) => Math.abs(a - b) <= most;

  /** 里面 24 的图标（网页自己的） */
  function icons(root) {
    return [...root.querySelectorAll("svg")].filter((svg) => {
      const { width, height } = box(svg);
      return near(width, T.insIconSize) && near(height, T.insIconSize) && !svg.closest(".himind-save-button");
    });
  }

  const isMark = (svg) => MARK_NAME.test(svg.getAttribute("aria-label") || "") || Boolean(svg.querySelector(MARK_SHAPE));

  /** 这个 section 是不是那一排；是就回书签那颗图标 */
  function markIn(section) {
    const { height } = box(section);
    if (!height || height > BAR_HEIGHT) return null;
    const found = icons(section);
    if (found.length < 3 || !found.every((one) => near(box(one).top, box(found[0]).top, 4))) return null;
    return found.reduce((last, one) => (box(one).left > box(last).left ? one : last));
  }

  /** 一条里带着编号的链接：发布时间那一个最准，没有就头一个 */
  function linked(root) {
    const all = [...(root?.querySelectorAll(LINKS) || [])].filter((one) => codeOf(one.href));
    return codeOf((all.find((one) => one.querySelector("time")) || all[0])?.href || "");
  }

  /** 已经弄清不是广告的，不再问 */
  const cleared = new Set();
  function isAd(code) {
    if (cleared.has(code)) return false;
    const answer = post.about(document, code);
    if (answer === "yes") cleared.add(code);
    return answer === "ad";
  }

  /** 横着的那一排：{ code, host, mark, article } */
  function bars() {
    const here = codeOf(location.href);
    const found = [...document.querySelectorAll("section")].flatMap((host) => {
      const mark = markIn(host);
      return mark ? [{ host, mark, article: host.closest("article"), dialog: host.closest(DIALOG) }] : [];
    });
    const covered = found.some((one) => one.dialog);
    return found.flatMap(({ host, mark, article, dialog }) => {
      // 点开的那一层照网址；底下的首页照每一条自己的链接，没有链接的只有单独打开的帖子页才照网址
      const code = dialog ? here || linked(article || dialog) : linked(article) || (covered ? "" : here);
      const opened = dialog ? true : !covered && code === here;
      return code && !isAd(code) ? [{ code, host, mark, article, opened }] : [];
    });
  }

  /** 整屏上下刷时右边那一列：同时摆着前后几条的，露在窗口中间的那一列才是网址写的那一条 */
  function column() {
    const code = codeOf(location.href);
    if (!code || isAd(code)) return null;
    const hosts = new Set();
    for (const icon of icons(document.body)) {
      if (box(icon).left < innerWidth * 0.4) continue; // 左边是网站自己的那一列
      let host = icon.parentElement;
      for (let up = 0; host && up < 10 && icons(host).length < 5; up += 1) host = host.parentElement;
      if (!host || hosts.has(host) || icons(host).length < 5) continue;
      const { width, height } = box(host);
      if (width <= COLUMN_WIDTH && height > width * 2) hosts.add(host);
    }
    const middle = (host) => Math.abs((box(host).top + box(host).bottom) / 2 - innerHeight / 2);
    const host = [...hosts].sort((a, b) => middle(a) - middle(b))[0];
    if (!host) return null;
    const all = icons(host);
    const mark = all.find(isMark) || all.at(-2); // 最底下一颗是「更多」
    const item = [...host.children].find((child) => child.contains(mark));
    return item ? { code, host, mark, before: item, opened: true } : null;
  }

  /** 一格一格的：链接本身就是一格 */
  function tiles(rows) {
    if (location.pathname.startsWith("/direct/")) return [];
    const taken = new Set(rows.map((one) => one.article).filter(Boolean));
    return [...document.querySelectorAll(LINKS)].flatMap((host) => {
      const code = codeOf(host.href);
      const { width, height } = box(host);
      if (!code || width < TILE || height < TILE || host.querySelector("time") || taken.has(host.closest("article"))) return [];
      return [{ code, host, tile: true }];
    });
  }

  /** 写在按钮上的数，变了才写 */
  function set(button, name, value) {
    if (button.style.getPropertyValue(name) !== value) button.style.setProperty(name, value);
  }

  /** 按钮照那一层的左上角算位置：网页没给它定位的补上 */
  function anchor(host) {
    if (getComputedStyle(host).position === "static") host.style.position = "relative";
  }

  /** 颜色跟着旁边的书签（深色时网页自己换） */
  function ink(button, mark) {
    const color = getComputedStyle(mark).color;
    const [red = 0, green = 0, blue = 0] = (color.match(/[\d.]+/g) || []).map(Number);
    set(button, "--himind-ink", color);
    set(button, "--himind-ink-soft", red + green + blue > 382 ? T.insInkSoftDark : T.insInkSoft);
  }

  function besideMark(button, { host, mark }) {
    const outer = box(host);
    const inner = box(mark);
    set(button, "--himind-left", `${Math.round((inner.left - outer.left - host.clientLeft - T.insGap - T.insIconSize) * 10) / 10}px`);
    set(button, "--himind-top", `${Math.round((inner.top - outer.top - host.clientTop) * 10) / 10}px`);
  }

  /** 按钮放到书签原来的位置，书签往下让：网页每一项之间的空有的写在上面、有的写在下面，放好了量一下再补 */
  function intoColumn(button, { host, mark, before }) {
    const above = before.previousElementSibling;
    const from = above ? box(above).top : 0;
    const was = box(mark).top - from;
    host.insertBefore(button, before);
    const up = above ? was - (box(button).top - box(above).top) : 0;
    const down = T.insIconSize + T.insColumnGap - (box(mark).top - box(button).top);
    button.style.margin = `${up}px 0 ${down}px`;
  }

  const fits = (button, spot) => button.parentElement === spot.host && button.dataset.himindId === spot.code
    && (!spot.before || button.nextElementSibling === spot.before);

  function make(spot) {
    const button = flow.makeButton(spot.code, spot.tile ? { cover: true } : { outline: spot.before ? "column" : true });
    set(button, "--himind-saved", T.insSaved);
    set(button, "--himind-failed", T.insFailed);
    if (spot.before) {
      intoColumn(button, spot);
    } else {
      anchor(spot.host);
      spot.host.append(button);
    }
    return button;
  }

  /** 打开就存：这一条齐了就交给保存流程（开没开、存没存过归它问）；等的时候换了一条、发现是广告，按钮拿掉了就不存 */
  function autoSave(button, spot, until = performance.now() + PATIENCE) {
    if (!button.isConnected) return;
    if (isAd(spot.code)) button.remove();
    else if (post.ready(post.ask(document, spot.code), !spot.before) || performance.now() > until) flow.autoSave(button);
    else setTimeout(() => autoSave(button, spot, until), AGAIN);
  }

  let pending = false;
  function place() {
    pending = false;
    const rows = bars();
    const stack = rows.length ? null : column();
    const wanted = [...rows, ...(stack ? [stack] : []), ...tiles(rows)];
    const kept = new Map();
    for (const button of Button.all()) {
      const spot = wanted.find((one) => !kept.has(one) && fits(button, one));
      if (spot) kept.set(spot, button);
      else button.remove();
    }
    for (const spot of wanted) {
      const mine = kept.get(spot);
      const button = mine || make(spot);
      // 网页把一条拿下又放回来的，中间存过没有对一下
      if (mine) flow.sync(mine);
      if (spot.tile) continue;
      ink(button, spot.mark);
      if (!spot.before) besideMark(button, spot);
      if (!mine && spot.opened) autoSave(button, spot);
    }
  }

  function schedule() {
    if (pending) return;
    pending = true;
    requestAnimationFrame(place);
  }

  new MutationObserver(schedule).observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ["href"] });
  // 换深浅色只换最外层的类名
  new MutationObserver(schedule).observe(document.documentElement, { attributes: true, attributeFilter: ["class", "style"] });
  document.addEventListener("himind-ins-moved", schedule);
  window.addEventListener("popstate", schedule);
  window.addEventListener("resize", schedule);
  // 整屏上下刷：滚停了，露在中间的换了一列（滚的是里面那一层，要在捕获时听）
  window.addEventListener("scrollend", schedule, true);
  schedule();
})();
