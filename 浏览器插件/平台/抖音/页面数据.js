(() => {
  "use strict";

  // 抖音作品的页面数据（抖音这条线第 02 张）：装在页面自己那一层（MAIN），document_start 就装上。
  // 抖音的作品和评论都是页面自己用 XMLHttpRequest 去要的（2026-12-17 核对录下的请求：直接打开的作品页要作品详情
  // /aweme/v1/web/aweme/detail/ 和评论 /aweme/v1/web/comment/list/；精选、推荐往下刷是 /aweme/v2/web/module/feed/，
  // 作品页右边的相关推荐是 /aweme/v1/web/aweme/related/），这里在请求回来时顺手看一眼，把作品按编号记下、评论按作品记下。
  // 只读不改、不另外去要：请求还是抖音自己发、自己收，任何一步出错都吞掉，绝不影响抖音本身。
  // 直接打开的图文作品页（第 06 张）不另去要作品详情，作品写在网页自带的页面流里：请求里没见过的那一条再去页面流里找（页面流.js，先装上）。
  // 插件那一层（作品数据.js）要的时候当场答：它在 document 上发一个 himind-douyin-ask 事件（detail 是作品编号），
  // 这里接着发一个 himind-douyin-aweme 事件（detail 是 JSON 字符串 { aweme, comments }，没有这一条是 "null"）。
  // 同一个页面里的事件是同步派发的，点保存那一刻读到的就是页面现在拿到的（评论加载了几条就是几条）。
  const ASK = "himind-douyin-ask";
  const ANSWER = "himind-douyin-aweme";
  const ID = /^\d{8,25}$/;
  // 记多少条作品：推荐往下刷一直在加，记最近的这些，早的丢掉（点保存的总是眼前这一条；一条几十 KB）
  const KEEP = 200;
  // 作品和评论都在这些接口里（只认路径：抖音有的接口不在 www 上）；别的接口（账号、设置、弹幕……）不看
  const API = /^\/aweme\/v\d\/web\//;
  const REPLIES = /\/comment\/list\/reply\//;
  const COMMENTS = /\/comment\/list\//;

  const awemes = new Map();
  /** 作品编号 → 评论编号 → 评论（回复挂在评论的 reply_comment 里） */
  const comments = new Map();

  /** 记下或换掉一样东西，放到最后（最近用过）；超过 KEEP 条丢掉最早的 */
  function keep(map, key, value) {
    map.delete(key);
    map.set(key, value);
    if (map.size > KEEP) map.delete(map.keys().next().value);
  }

  /** 像一条作品：有作品编号、作者，带视频或图 */
  function isAweme(value) {
    return typeof value.aweme_id === "string" && ID.test(value.aweme_id) && value.author && typeof value.author === "object"
      && (value.video || value.images);
  }

  /** 从一份回复里找出所有作品：列表里每一项、作品详情；精选那一种把作品写成 JSON 字符串（cards[].aweme），也拆开看 */
  function collect(value, depth = 0) {
    if (depth > 8 || !value) return;
    if (typeof value === "string") {
      if (value.length > 64 && value.startsWith("{") && value.includes('"aweme_id"')) {
        try {
          collect(JSON.parse(value), depth + 1);
        } catch {
          // 不是 JSON：不看
        }
      }
      return;
    }
    if (typeof value !== "object") return;
    if (!Array.isArray(value) && isAweme(value)) {
      keep(awemes, value.aweme_id, value);
      return;
    }
    for (const child of Array.isArray(value) ? value : Object.values(value)) collect(child, depth + 1);
  }

  const cid = (comment) => (comment && typeof comment.cid === "string" ? comment.cid : "");

  /** 评论列表的一页：按作品编号记，同一条评论后来的那份换掉先来的，先前展开过的回复留着 */
  function addComments(list) {
    for (const comment of list) {
      const owner = String(comment?.aweme_id || "");
      if (!ID.test(owner) || !cid(comment)) continue;
      const known = comments.get(owner) || new Map();
      const before = known.get(cid(comment));
      known.set(cid(comment), before ? { ...comment, reply_comment: merge(before.reply_comment, comment.reply_comment) } : comment);
      keep(comments, owner, known);
    }
  }

  /** 先有的回复和新来的并成一份：按回复编号去重，同一条换成新来的那份，先有的排在前面 */
  function merge(known, incoming) {
    const all = new Map();
    for (const reply of [...(Array.isArray(known) ? known : []), ...(Array.isArray(incoming) ? incoming : [])]) {
      if (cid(reply)) all.set(cid(reply), reply);
    }
    return [...all.values()];
  }

  /** 展开回复的一页：挂到它回的那条评论下面（回复写着 reply_id，没写照请求地址里的 comment_id） */
  function addReplies(list, url) {
    const parent = url.searchParams.get("comment_id") || "";
    for (const reply of list) {
      const owner = String(reply?.aweme_id || "");
      const known = comments.get(owner);
      const target = [String(reply?.reply_id || ""), parent].map((key) => known?.get(key)).find(Boolean);
      if (!target || !cid(reply)) continue;
      target.reply_comment = merge(target.reply_comment, [reply]);
    }
  }

  function read(url, body) {
    const data = typeof body === "string" ? (body ? JSON.parse(body) : null) : body;
    if (!data || typeof data !== "object") return;
    if (REPLIES.test(url.pathname)) {
      if (Array.isArray(data.comments)) addReplies(data.comments, url);
      return;
    }
    if (COMMENTS.test(url.pathname)) {
      if (Array.isArray(data.comments)) addComments(data.comments);
      return;
    }
    collect(data);
  }

  const originalOpen = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function himindOpen(method, url, ...rest) {
    try {
      this.__himindUrl = new URL(String(url || ""), location.href);
      if (!this.__himindHooked && API.test(this.__himindUrl.pathname)) {
        this.__himindHooked = true;
        this.addEventListener("load", () => {
          try {
            if (!API.test(this.__himindUrl.pathname)) return; // 同一个请求对象被拿去发别的请求
            const type = this.responseType;
            if (type === "json") read(this.__himindUrl, this.response);
            else if (type === "" || type === "text") read(this.__himindUrl, this.responseText);
          } catch {
            // 不是 JSON 或格式变了：这次不收，抖音照常
          }
        });
      }
    } catch {
      // 同上
    }
    return originalOpen.call(this, method, url, ...rest);
  };

  function answer(id) {
    const aweme = awemes.get(id) || globalThis.HimindDouyinStream?.read(globalThis.__pace_f, id);
    if (!aweme) return "null";
    return JSON.stringify({ aweme, comments: [...(comments.get(id)?.values() || [])] });
  }

  document.addEventListener(ASK, (event) => {
    let detail = "null";
    try {
      const id = typeof event.detail === "string" ? event.detail : "";
      if (ID.test(id)) detail = answer(id);
    } catch {
      detail = "null";
    }
    document.dispatchEvent(new CustomEvent(ANSWER, { detail }));
  });
})();
