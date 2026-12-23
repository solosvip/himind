(() => {
  "use strict";

  // 在推特页面上找到每条推文的操作栏，把保存按钮放到最右边（分享按钮之后）。新版推特（2026-12 起，x-web）和旧版都认。
  // 只管「放在哪、给哪条」；按钮外观在 通用/保存按钮.js，保存流程在 通用/保存流程.js。
  const data = globalThis.HimindXTweets;
  const Button = globalThis.HimindSaveButton;
  const flow = globalThis.HimindSaveFlow.create({
    source: data.SOURCE,
    keyOf: data.keyOf,
    prepare: (id, action) => data.prepare(id, action, window.location.href),
  });
  const AD_LABELS = new Set(["Ad", "广告", "廣告", "プロモーション", "スポンサー", "Promoted"]);
  // 新版推特（2026-12 起）操作栏里每一项带 data-engagement-action；旧版靠 data-testid。两样都认。
  const NEW_ACTIONS = "[data-engagement-action]";
  const ACTIONS = `${NEW_ACTIONS},[data-testid="reply"],[data-testid="like"],[data-testid="unlike"],[data-testid="retweet"],[data-testid="unretweet"]`;
  const LARGE_ICON = 21; // 旧版：普通操作栏图标 18.75px，详情页主推文的 22.5px；长文页操作栏虽高，图标仍是普通的。
  const NEW_LARGE_ICON = 19.5; // 新版：普通的 18.75px，详情页主推文的 20px。
  // 新版推特这条推文自己的链接：正好是 /某人/status/编号，不带 /photo、/analytics、?t= 这些尾巴。
  const STATUS_PATH = /^\/[^/]+\/status\/(\d+)$/;
  // 新版里不算本条的链接：引用卡整张是 role="link"，视频上那行「来自某某」在带 data-press-control 的视频区里。
  const NOT_OWN = '[role="link"], [data-press-control]';
  const adChecked = new WeakMap(); // 卡片 → { id, ad }，同一张卡片同一条推文只扫一次文字。

  // 长文页面里推特把整篇长文（也是 article）套在推文卡片里面；只认最外层那张卡片。
  function isOutermost(article) {
    return !article.parentElement?.closest("article");
  }

  // 本条推文的编号取自包着发布时间的链接：引用卡里的时间不是链接，转推卡的时间链接指向原文。
  // 新版推特的时间不再是 <time>：认这条推文自己的链接（头上那个时间，详情页主推文在底下），跳过引用卡和视频区里的。
  function statusId(article) {
    for (const time of article.querySelectorAll('a[href*="/status/"] time')) {
      const match = time.closest("a").href.match(/\/status\/(\d+)/);
      if (match) return match[1];
    }
    for (const link of article.querySelectorAll('a[href*="/status/"]')) {
      const match = link.getAttribute("href")?.match(STATUS_PATH);
      const box = link.parentElement?.closest(NOT_OWN);
      if (match && !(box && article.contains(box))) return match[1];
    }
    return "";
  }

  // 这一页打开的是哪条推文（地址里 /status/ 后面的编号）：收件箱里的推文从 himind 打开时就是它，
  // himind 设置里开着「收件箱里的推文」、它又在收件箱里等着，放好按钮就存（公众号这条线第 17 张；问 himind 在 保存流程.js 的 autoSave）
  function openedId() {
    return window.location.pathname.match(/\/status\/(\d+)/)?.[1] || "";
  }

  // 一般一条推文一个操作栏；长文页标题下和文末各有一个，两处都放按钮。
  // 新版推特的视频区也是 role="group"：新版只认带操作项的那几排，不拿第一个凑数。
  function actionBars(article) {
    const groups = [...article.querySelectorAll('[role="group"]')];
    const bars = groups.filter((bar) => bar.querySelector(ACTIONS));
    if (bars.length || article.querySelector(NEW_ACTIONS)) return bars;
    return groups.slice(0, 1);
  }

  // 按钮放在哪一格里：新版推特的 Grok、书签、分享挤在操作栏最后一格，各占一个方格，按钮跟在分享后面也占一格；
  // 旧版直接放在操作栏最后。
  function slotOf(bar) {
    const share = bar.querySelector('[data-engagement-action="share"]');
    const slot = share?.parentElement;
    return slot && slot !== bar && bar.contains(slot) ? slot : bar;
  }

  // 跟着推特自己的图标定大小和摆法：按钮总在最后，第一个图标一定是推特的（回复）。
  function layoutOf(bar) {
    const cell = Boolean(bar.querySelector(NEW_ACTIONS));
    const icon = bar.querySelector("svg")?.getBoundingClientRect().width || 0;
    return { cell, large: icon >= (cell ? NEW_LARGE_ICON : LARGE_ICON) };
  }

  function looksLikeAd(article, id) {
    const known = adChecked.get(article);
    if (known?.id === id) return known.ad;
    // 只看最里层的小标签：长文卡片里文字很多，逐层拼整段文字会很慢。
    const ad = [...article.querySelectorAll("span, div")].some((node) =>
      node.childElementCount === 0 && AD_LABELS.has((node.textContent || "").trim()),
    );
    adChecked.set(article, { id, ad });
    return ad;
  }

  function instrument(article) {
    if (!article.isConnected || !isOutermost(article)) return;
    const id = statusId(article);
    const bars = id && !data.isPromoted(id) && !looksLikeAd(article, id) ? actionBars(article) : [];
    const slots = bars.map(slotOf);
    // 推特把这张卡片换成了别的推文、或操作栏重建了：旧按钮拿掉。
    Button.within(article).forEach((button) => {
      if (button.dataset.himindId !== id || !slots.includes(button.parentElement)) button.remove();
    });
    bars.forEach((bar, index) => {
      const slot = slots[index];
      const existing = Button.childOf(slot);
      if (!existing) {
        const button = flow.makeButton(id, layoutOf(bar));
        slot.append(button);
        if (id === openedId()) flow.autoSave(button);
        return;
      }
      flow.sync(existing);
      if (slot.lastElementChild !== existing) slot.append(existing); // 推特重绘后插到了我们后面。
    });
  }

  function articlesAround(node) {
    const found = new Set();
    if (!(node instanceof Element)) return found;
    const outer = node.closest("article");
    if (outer) found.add(outer);
    node.querySelectorAll("article").forEach((article) => found.add(article));
    return found;
  }

  function scan(root = document) {
    root.querySelectorAll("article").forEach(instrument);
  }

  function observe() {
    new MutationObserver((changes) => {
      const touched = new Set();
      for (const change of changes) {
        // 推特换卡片内容时一般是换节点；偶尔只改链接地址，也要重新认一下是哪条推文。
        if (change.type === "attributes") articlesAround(change.target).forEach((article) => touched.add(article));
        change.addedNodes.forEach((node) => articlesAround(node).forEach((article) => touched.add(article)));
      }
      touched.forEach((article) => {
        // 套在里面的长文卡片有变化时，交给最外层卡片处理。
        let outer = article;
        while (outer.parentElement?.closest("article")) outer = outer.parentElement.closest("article");
        instrument(outer);
      });
    }).observe(document.body, { childList: true, subtree: true, attributes: true, attributeFilter: ["href"] });
  }

  function receive(event) {
    const message = event.data;
    if (
      event.source !== window ||
      event.origin !== window.location.origin ||
      message?.channel !== "himind-save" ||
      message?.kind !== "x-tweets"
    ) return;
    if (Array.isArray(message.tweets) && message.tweets.length) {
      data.add(message.tweets);
      flow.refresh();
    }
    if (Array.isArray(message.promotedIds) && message.promotedIds.length) {
      data.addPromoted(message.promotedIds);
      for (const id of message.promotedIds) {
        if (data.isPromoted(id)) Button.forId(id).forEach((button) => button.remove());
      }
    }
  }

  // 收数据要从最早就开始，推特的第一批响应可能比页面搭好还早到。
  window.addEventListener("message", receive);

  function start() {
    scan();
    observe();
  }

  if (document.body) start();
  else document.addEventListener("DOMContentLoaded", start, { once: true });
})();
