(() => {
  "use strict";

  // 普通网页右下角的小圆钮（网页这条线第 02 张；样子是用户 2026-12-21 在问答台选的 A：整颗一直露着）。点一下存下这一页，存过的打开就是蓝勾。
  // 已经有自己保存按钮的平台、本机地址不放（manifest 的 exclude_matches）。
  // 小圆钮、悬停说明、提示条都装在自己的一层里（closed shadow root，标签名 himind-dot）：网页的样式改不到它们，它们也不往网页里加样式；
  // 以后存网页原样时后台照这个标签名把它去掉。视频全屏、打印时不出现。
  // 平时只拿网址问本机 himind 存过没有，不读网页内容；点了才请后台把取正文的那一份放进来（正文.js）。
  // 有的网站的某一类页存成它自己的来源（HimindDotSource：GitHub 的项目主页，平台/GitHub/项目.js），那几页照它认、照它交；同一个网站别的页还是网页。
  // 不碍事（网页这条线第 04 张）：网站自己角上有按钮的让到它们上面（位置.js），按住能上下拖、每个网站各记各的（拖动.js），
  // 右键「不再显示」（菜单.js）；哪些网站关了、整个关没关照插件存着的那一份（小圆钮设置.js），变了当场跟着变。
  // 正文存下以后接着请后台把整页打包交给 himind（原版，网页这条线第 03 张），两样都好了才变蓝勾；原版没存成说一声为什么。
  const protocol = globalThis.HimindProtocol;
  const { linkOf } = globalThis.HimindWebLink;
  const T = globalThis.HimindVisualTokens;
  const place = globalThis.HimindDotPlace;
  const SOURCE = "web";
  const TAG = "himind-dot";
  const STALE = "插件已更新，请刷新页面后重试";
  const UNREADABLE = "无法读取此网页，请刷新页面后重试";
  // 原版没存成是为什么（协议.js 的 PAGE_PROBLEMS）
  const PAGE_PROBLEMS = Object.freeze({
    [protocol.PAGE_PROBLEMS.tooBig]: `此网页过大（超过 ${protocol.MAX_PAGE_BYTES >> 20} MB）`,
    [protocol.PAGE_PROBLEMS.notPacked]: "Chrome 未能打包此网页",
  });
  // 有的网站每次重画都把不是它自己的东西去掉：放回去这么多回还留不住，就不再放，不跟它来回抢
  const MOST_RETURNS = 20;
  // 插件存着的两份：关了哪些网站（小圆钮设置.js 写）、每个网站拖到了离底多远
  const SETTING_KEY = "webDot";
  const PLACES_KEY = "webDotPlaces";
  const SITE = location.hostname.replace(/^www\./, "");
  const USUAL = parseInt(T.dotBottom, 10);
  // 网页开着以后隔这么久各量一回：客服、回到顶部这种常常晚几秒才冒出来（ms）
  const LOOK_AFTER = [300, 1200, 3000, 8000];
  // 滚动、窗口变大小、网页添了东西：停下来这么久再量（ms）
  const LOOK_PAUSE = 200;

  if (!/^(text\/html|application\/xhtml\+xml)$/.test(document.contentType)) return;

  const host = document.createElement(TAG);
  host.style.cssText = `all:initial!important;position:fixed!important;left:0!important;top:0!important;width:0!important;height:0!important;`
    + `z-index:${T.overlayDepth}!important;display:block!important`;
  const root = host.attachShadow({ mode: "closed" });
  const style = document.createElement("style");
  style.textContent = `
    .spot{position:fixed;right:${T.dotRight};bottom:${T.dotBottom};transition:bottom ${T.dotDuration};touch-action:none}
    .spot[data-dragging]{transition:none}
    .spot[data-dragging] *{cursor:grabbing!important}
    @media (prefers-reduced-motion:reduce){.spot{transition:none}}
    :host([data-away]) .spot,:host([data-off]) .spot{display:none}
    @media print{:host{display:none!important}}
  `;
  const spot = document.createElement("div");
  spot.className = "spot";
  root.append(style, spot);

  /** 请后台把取正文的那一份放进这一页；放好了是 null，没放成是给用户看的话 */
  async function loadReader() {
    if (globalThis.HimindWebPage) return null;
    try {
      if (!chrome.runtime?.id) return STALE;
      await chrome.runtime.sendMessage({ type: "himind:webReader" });
    } catch {
      return chrome.runtime?.id ? UNREADABLE : STALE;
    }
    return globalThis.HimindWebPage ? null : UNREADABLE;
  }

  /** 取这一页；内容在框里的请后台读那个框，读到了用框里的正文（frame 是哪个框），读不到照外层的 */
  async function readPage(link) {
    const { frame, ...raw } = globalThis.HimindWebPage.read(link);
    if (!frame) return { raw };
    try {
      const reply = await chrome.runtime.sendMessage({ type: "himind:webFrame", payload: { ...frame, title: raw.title } });
      return reply?.inside ? { raw: { ...raw, ...reply.inside }, frame } : { raw };
    } catch {
      return { raw };
    }
  }

  /** 接着存原版；存好了是 null，没存成是给用户看的话 */
  async function savePage(item, action, frame) {
    const payload = { item, width: innerWidth, height: innerHeight, ...(frame && { frame }) };
    const result = await chrome.runtime.sendMessage({ type: "himind:page", payload });
    if (result?.kind === "ok") return null;
    const why = PAGE_PROBLEMS[result?.problem] || (result?.kind === "rejected" ? result.error : "无法连接 himind");
    return `${action === "refresh" ? "已重新抓取正文，未更新原版" : "已保存正文，未保存原版"}：${why}`;
  }

  async function prepare(key, action) {
    const problem = await loadReader();
    if (problem) return { problem, failure: true };
    const link = linkOf(location.href);
    // 等的那一下网页换了一篇：存哪篇说不清，让用户再点一次
    if (!link || link.key !== key) return { problem: "页面已切换，请重新点按" };
    const { raw, frame } = await readPage(link);
    return {
      key,
      payload: protocol.makeCollect({ source: SOURCE, kind: "article", action, pageUrl: link.url, rootId: key, rootUrl: link.url, raw }),
      savedText: raw.site ? `已保存「${raw.site}」的网页` : "已保存此网页",
      updatedText: "已重新抓取此网页",
      follow: (item) => savePage(item, action, frame),
    };
  }

  const flow = globalThis.HimindSaveFlow.create({ source: SOURCE, keyOf: (id) => id, prepare, view: true, root });
  const own = globalThis.HimindDotSource || null;
  const ownFlow = own && globalThis.HimindSaveFlow.create({
    source: own.source, keyOf: (id) => id, prepare: own.prepare, pageUrl: own.pageUrl, view: true, root,
  });
  let shown = "";
  let on = false;

  /** 网址换了一篇（站内跳转不刷新页面），换一颗管新那一篇的 */
  function update() {
    if (!on) return;
    const ownId = own?.idHere() || null;
    const id = ownId || linkOf(location.href)?.key;
    const place = `${ownId ? own.source : SOURCE}:${id}`;
    if (!id || place === shown) return;
    shown = place;
    spot.replaceChildren((ownId ? ownFlow : flow).makeButton(id, { dot: true, root }));
  }

  // —— 放多高
  let bottom = USUAL;
  /** 用户在这个网站拖到的地方；没拖过是 null */
  let chosen = null;
  let lookTimer = 0;

  function put(next) {
    bottom = place.within(next, innerHeight);
    spot.style.bottom = `${bottom}px`;
  }

  /** 用户拖过的照用户的；没拖过的看网站自己有没有东西在那里。看不见的网页不量，回来再量 */
  function settle() {
    if (!on || spot.hasAttribute("data-dragging") || document.hidden) return;
    put(chosen ?? place.clear({ taken: place.taken(host), height: innerHeight, from: USUAL }));
  }
  function settleSoon() {
    clearTimeout(lookTimer);
    lookTimer = setTimeout(settle, LOOK_PAUSE);
  }

  async function remember() {
    const places = (await chrome.storage.local.get(PLACES_KEY))[PLACES_KEY] || {};
    await chrome.storage.local.set({ [PLACES_KEY]: { ...places, [SITE]: chosen } });
  }

  globalThis.HimindDotDrag.attach(spot, {
    now: () => bottom,
    move: put,
    done(next) {
      put(next);
      chosen = bottom;
      remember().catch(() => {}); // 插件刚更新过，这一页的记不了：这一页里照样放在这
    },
    cancel: settle,
  });

  // —— 关掉、恢复
  function show(setting) {
    const wanted = setting?.on !== false && !setting?.hidden?.includes(SITE);
    if (wanted === on) return;
    on = wanted;
    host.toggleAttribute("data-off", !on);
    globalThis.HimindDotMenu.close();
    if (!on) return;
    attach();
    update();
    settle();
  }

  async function hideHere() {
    globalThis.HimindToast.toast(`已在「${SITE}」上隐藏，可在 himind 设置的「收集」中恢复`, "success", null, root);
    show({ hidden: [SITE] });
    await ask(SITE);
  }

  /** 请插件后台问一次 himind，问到了记进存储，这一页和别的网页都照存储变；没问成照旧 */
  async function ask(hide) {
    try {
      await chrome.runtime.sendMessage({ type: "himind:webDot", payload: { hide } });
    } catch { /* 插件刚更新过，这一页刷新以后再说 */ }
  }

  spot.addEventListener("contextmenu", (event) => {
    event.preventDefault();
    event.stopPropagation();
    // 键盘叫出来的（Shift + F10）没有按哪个鼠标键
    globalThis.HimindDotMenu.show({ root, anchor: spot, label: `在「${SITE}」上不再显示`, run: hideHere, byKey: event.button !== 2 });
  }, true);

  let returns = 0;
  function attach() {
    if (!on || host.isConnected || returns > MOST_RETURNS) return;
    returns += 1;
    document.documentElement.append(host);
  }

  async function start() {
    const saved = await chrome.storage.local.get([SETTING_KEY, PLACES_KEY]);
    const kept = saved[PLACES_KEY]?.[SITE];
    chosen = Number.isFinite(kept) ? kept : null;
    show(saved[SETTING_KEY]);
    chrome.storage.onChanged.addListener((changes, area) => {
      if (area !== "local") return;
      if (changes[SETTING_KEY]) show(changes[SETTING_KEY].newValue);
      const moved = changes[PLACES_KEY]?.newValue?.[SITE];
      if (Number.isFinite(moved) && moved !== chosen) {
        chosen = moved;
        settle();
      }
    });
    ask();
  }

  start();
  new MutationObserver(attach).observe(document, { childList: true });
  new MutationObserver(attach).observe(document.documentElement, { childList: true });
  // 只看网页最外面添没添东西（客服、弹出来的条多半直接挂在那里），里面的不看，免得网页一动就量
  if (document.body) new MutationObserver(settleSoon).observe(document.body, { childList: true });
  for (const wait of LOOK_AFTER) setTimeout(settle, wait);
  window.addEventListener("scroll", settleSoon, { passive: true, capture: true });
  window.addEventListener("resize", settleSoon);
  // 在 himind 里改完回到网页，就照新的来
  window.addEventListener("focus", () => ask());
  document.addEventListener("visibilitychange", () => {
    if (!document.hidden) settle();
  });
  globalThis.navigation?.addEventListener("currententrychange", update);
  window.addEventListener("popstate", update);
  window.addEventListener("hashchange", update);
  own?.watch(update);
  // 视频全屏时、这一页放了平台自己的保存按钮时（HimindDotAway：哔哩哔哩的动态页，平台/哔哩哔哩/图文保存界面.js），让开
  let taken = false;
  const stepAside = () => host.toggleAttribute("data-away", taken || Boolean(document.fullscreenElement));
  globalThis.HimindDotAway?.watch((has) => {
    taken = has;
    stepAside();
  });
  document.addEventListener("fullscreenchange", stepAside);
})();
