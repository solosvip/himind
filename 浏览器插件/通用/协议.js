(() => {
  "use strict";

  // 插件与 himind 本机后台共享的唯一协议来源。字段、路径和值全用英文，便于 Swift 后台直接实现。
  const DEFAULT_PORT = 17861;
  const API = Object.freeze({
    collect: "/v1/collect",
    collected: "/v1/collected",
    // 哪些来源自动保存：回 { status: "ok", auto_save: { wechat: 公众号自动保存开没开（第 05 张）, x: 收件箱里的推文开没开（第 17 张），
    // xhs: 小红书自动保存开没开（小红书这条线第 04 张）, douyin: 抖音自动保存开没开（抖音这条线第 04 张），
    // reddit: Reddit 自动保存开没开（Reddit这条线第 05 张）, youtube: YouTube 自动保存开没开（YouTube这条线第 06 张）,
    // bili: 哔哩哔哩自动保存开没开（哔哩哔哩这条线第 10 张）, ins: Instagram 自动保存开没开（Instagram这条线第 06 张） } }。
    // 打开推文时带上 { source: "x", member: 推文编号 }，还回 waiting：这条在不在收件箱里等着；两样都对才存。
    // 只读，开关只在 himind 的设置「收集」页里改
    autoSave: "/v1/autosave",
    // 撤销刚自动存下的那一篇（公众号这条线第 06 张）：带上收件回话里的 undo 凭证，himind 把这一篇移进废纸篓，回 { status: "ok" }；
    // 凭证只撤它对应的那一篇、只能用一回，几分钟后过期（过期回 410 + error）。只收插件发来的
    uncollect: "/v1/uncollect",
    // 报到（插件跟着himind走第 02 张）：插件装上、Chrome 启动、之后每两分钟说一声自己在、是哪一版（plugin，manifest 的 version）；
    // 回 { status: "ok", plugin: himind 应用里带的那份插件的版本 }（开发时直接跑的 himind 不带 plugin）。只收插件发来的
    hello: "/v1/hello",
    // 普通网页的小圆钮（网页这条线第 04 张）：带上 hide（用户刚在网页上右键关掉的网站，没有就空着），
    // 回 { status: "ok", on: 整个出不出现, hidden: [关了的网站] }。恢复、总开关只在 himind 的设置「收集」页里。只收插件发来的
    webDot: "/v1/dot",
    // 普通网页的原版（网页这条线第 03 张）：正文收下以后接着交，正文是 Chrome 的整页打包（不是 JSON），地址后面写哪一条、网页当时多宽多高（pagePath）；
    // 打不成包、太大没交的，写上为什么（PAGE_PROBLEMS），不带正文。回 { status: "ok" }。只收插件发来的
    page: "/v1/page",
    // 会动的网页的源代码（网页这条线第 09 张，源代码.js）：原版交完以后接着交，拼法见 源代码.js 的 pack，地址后面写哪一条（livePath）。
    // 回 { status: "ok" } 只是收下了，放不放得动 himind 自己断网试。只收插件发来的
    live: "/v1/live",
  });
  // POST /v1/collect 成功时只会返回其中一个状态，带 item_id（这一条在 himind 里的编号，「在 himind 里看」照它定位）；
  // accepted、restored 还带 undo（撤销凭证，见 API.uncollect）；拒绝时返回 rejected + error。
  // 本机后台必须校验 Origin：带了 Origin 的只收以 chrome-extension:// 开头的（网页发来的一律拒收）；
  // 不带 Origin 的是命令行、himind 自己的外框这些本机程序，也收。并限制请求体大小。
  const COLLECT_STATUS = Object.freeze({
    accepted: "accepted", // 首次按 source + root.id 收下。
    alreadyCollected: "already_collected", // 同一条此前已经收下。
    updated: "updated", // 用户手动 refresh 后用这次的已加载内容更新。
    restored: "restored", // 这条在 himind 的废纸篓里，再点保存就从废纸篓放回来。
    rejected: "rejected", // 后台拒绝，error 说明原因。
  });
  // 第 2 版（2026-12-03）：各平台的原始数据放进 raw，收藏的种类加「文章」。himind 照旧收第 1 版的推文请求。
  const VERSION = 2;
  // 一条收藏是什么：推文（X 的一整个对话）、文章（公众号等）、笔记（小红书，小红书这条线第 02 张）、视频（抖音，抖音这条线第 02 张）、
  // 帖子（Reddit，Reddit这条线第 02 张；Instagram 的帖子和短视频，Instagram这条线第 05 张）
  const KINDS = Object.freeze(["tweet", "article", "note", "video", "post", "project"]);
  // 一次收件请求体的上限。长文加几百条评论也只有几 MB；后台按这个数拒收，插件发送前也按它先查。
  const MAX_BODY_BYTES = 16 * 1024 * 1024;
  // 一页的原版最多多大，后台也按这个数拒收
  const MAX_PAGE_BYTES = 60 * 1024 * 1024;
  // 一份源代码里最多几个文件，后台也按这个数拒收；多大照 MAX_PAGE_BYTES
  const MAX_LIVE_FILES = 600;
  // 原版没交成是为什么：太大、Chrome 没打成包。himind 记下来，详情里照它说
  const PAGE_PROBLEMS = Object.freeze({ tooBig: "too_big", notPacked: "not_packed" });

  function localUrl(path) {
    return `http://127.0.0.1:${DEFAULT_PORT}${path}`;
  }

  function uniqueIds(ids) {
    return [...new Set(ids.map((id) => String(id || "").trim()).filter(Boolean))];
  }

  /**
   * 收件请求：source 标明平台；kind 是收藏的种类（KINDS）；action 为 save 或 refresh。
   * root 是这条收藏在平台上的编号和链接；raw 是这个平台自己的原始数据，后台由这个平台的适配器读，字段各平台各管各的
   * （X 见 平台/推特/推文数据.js：{ conversation_id, tweets }）。page_url / captured_at 只帮助诊断和记录。
   * play（可选）是会失效、带账号的播放地址（哔哩哔哩这条线第 06 张）：himind 只在内存里留到失效，不和 raw 一起存。
   */
  function makeCollect({ source, kind, action, pageUrl, rootId, rootUrl, raw, capturedAt, play = null }) {
    if (!String(source || "").trim()) throw new Error("Missing source");
    if (!KINDS.includes(kind)) throw new Error("Unsupported collection kind");
    if (!["save", "refresh"].includes(action)) throw new Error("Unsupported collect action");
    if (!String(rootId || "").trim()) throw new Error("Missing root id");
    if (!raw || typeof raw !== "object" || Array.isArray(raw) || !Object.keys(raw).length) throw new Error("Missing raw data");
    return {
      version: VERSION,
      source: String(source),
      action,
      page_url: String(pageUrl || ""),
      root: {
        kind,
        id: String(rootId),
        url: String(rootUrl || ""),
      },
      raw,
      ...(play ? { play } : {}),
      captured_at: capturedAt || new Date().toISOString(),
    };
  }

  /**
   * 查询请求：后台返回其中「已收过」的编号，供蓝勾回显。某编号是已收收藏的 root，
   * 或在某条已收收藏的 tweets 里，都算收过（对话里的评论也显示蓝勾，再点就是重新抓取）。
   * pageUrl（可选）：这一页的地址（剥掉登录凭据）。公众号文章页带上：这一篇早就存过时，himind 照它把手机发来的名单里这一篇划掉
   * （公众号这条线第 09 张：自动保存关着、从名单打开只打勾不再存，不带地址就划不掉）。
   */
  function makeCollectedQuery({ source, ids, pageUrl }) {
    if (!String(source || "").trim()) throw new Error("Missing source");
    const query = { version: VERSION, source: String(source), ids: uniqueIds(ids || []) };
    if (String(pageUrl || "").trim()) query.page_url = String(pageUrl);
    return query;
  }

  /** 报到请求：plugin 是插件自己的版本（manifest 的 version）；stuck：为了 himind 带的新版重新加载过，读到的还是旧的 */
  function makeHello({ plugin, stuck = false }) {
    if (!String(plugin || "").trim()) throw new Error("Missing plugin version");
    return { version: VERSION, plugin: String(plugin), ...(stuck ? { stuck: true } : {}) };
  }

  /** 撤销请求：source 标明平台，undo 是收件回话里的撤销凭证 */
  function makeUncollect({ source, undo }) {
    if (!String(source || "").trim()) throw new Error("Missing source");
    if (!String(undo || "").trim()) throw new Error("Missing undo token");
    return { version: VERSION, source: String(source), undo: String(undo) };
  }

  /** 交原版的地址：item 是收件回话里的编号；width、height 是网页那一块当时多宽多高；没交成的只写 problem */
  function pagePath({ item, width, height, problem }) {
    if (!Number.isSafeInteger(item) || item <= 0) throw new Error("Missing item id");
    return `${API.page}?${new URLSearchParams(problem ? { item, problem } : { item, width, height })}`;
  }

  /** 交源代码的地址：item 是收件回话里的编号 */
  function livePath(item) {
    if (!Number.isSafeInteger(item) || item <= 0) throw new Error("Missing item id");
    return `${API.live}?item=${item}`;
  }

  globalThis.HimindProtocol = Object.freeze({
    API,
    COLLECT_STATUS,
    DEFAULT_PORT,
    KINDS,
    MAX_BODY_BYTES,
    MAX_LIVE_FILES,
    MAX_PAGE_BYTES,
    PAGE_PROBLEMS,
    VERSION,
    livePath,
    localUrl,
    makeCollect,
    makeCollectedQuery,
    makeHello,
    makeUncollect,
    pagePath,
  });
})();
