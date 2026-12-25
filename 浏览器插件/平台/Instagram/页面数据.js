(() => {
  "use strict";

  // Instagram 帖子的页面数据（Instagram这条线第 05 张）：装在页面自己那一层（MAIN），document_start 就装上。
  // 网页要数据只走 /graphql/query 和 /api/graphql 两个地址（2026-12-24 看过登录以后的首页、点开的帖子、整屏短视频），
  // 第一屏写在页面里的 script[type="application/json"]。这里在请求回来时顺手看一眼，帖子按编号记下、评论按帖子记下。
  // 一层层的名字常换，所以都照样子认，不照路径找。只读不改、不另外去要；任何一步出错都吞掉，绝不影响网页本身。
  // 快拍不记；广告只记它的编号，好让插件那一层不往上面放按钮。
  // 插件那一层（帖子数据.js）要的时候当场答：它在 document 上发 himind-ins-ask（detail 是编号，前面带「?」是只问有没有），
  // 这里接着发 himind-ins-post（detail 是 { media, comments } 的 JSON，没有是 "null"；只问有没有的答 "yes"、"ad"、"null"）。
  // 网页换网址不重新载入，也不出声：这里包一下 history，换了就发一个 himind-ins-moved。
  const { CODE, codeOf } = globalThis.HimindInsCode;
  const ASK = "himind-ins-ask";
  const ANSWER = "himind-ins-post";
  const MOVED = "himind-ins-moved";
  // 记多少条帖子：首页往下刷一直在加，记最近的这些（点保存的总是眼前这一条）
  const KEEP = 200;
  const API = /^\/(?:graphql\/query|api\/graphql|api\/v1\/(?:media|feed|clips)\/.*)\/?$/;
  const NUMBER = /^\d{1,40}$/;
  // 正文够长的才拆：一份回话里没有这几个字，就既没有帖子也没有评论
  const WORTH = /"(?:taken_at|comment_like_count|child_comment_count)"/;

  // 答的时候只给 himind 要的（同后台的 InsKeep）：看的人赞没赞过、存没存过、关没关注作者，一样都不交出去
  const PERSON = ["pk", "id", "username", "full_name", "profile_pic_url", "is_verified"];
  const PICTURE = ["pk", "id", "media_type", "original_width", "original_height", "image_versions2", "display_uri", "video_versions",
    "video_duration", "video_dash_manifest", "has_audio", "accessibility_caption"];
  const MUSIC = ["music_info", "original_sound_info"];
  const WANTED = {
    media: [...PICTURE, "code", "product_type", "taken_at", "caption", "user", "coauthor_producers", "location", "like_count", "comment_count",
      "play_count", "view_count", "like_and_view_counts_disabled", "carousel_media", "carousel_media_count", "clips_metadata", "music_metadata"],
    carousel_media: PICTURE,
    image_versions2: ["candidates"],
    candidates: ["url", "width", "height"],
    video_versions: ["url", "width", "height", "type"],
    caption: ["text"],
    user: PERSON,
    coauthor_producers: PERSON,
    ig_artist: PERSON,
    location: ["pk", "name"],
    clips_metadata: MUSIC,
    music_metadata: MUSIC,
    music_info: ["music_asset_info"],
    music_asset_info: ["title", "display_artist"],
    original_sound_info: ["original_audio_title", "ig_artist"],
    comments: ["pk", "id", "text", "created_at", "comment_like_count", "child_comment_count", "parent_comment_id", "user"],
  };

  const posts = new Map();
  /** 帖子（"n" + 数字编号，或者 "c" + 网址里那一段）→ 评论编号 → 评论 */
  const comments = new Map();
  const ads = new Set();

  /** 放到最后（最近用过）；超过 KEEP 条丢掉最早的 */
  function keep(map, key, value) {
    map.delete(key);
    map.set(key, value);
    if (map.size > KEEP) map.delete(map.keys().next().value);
  }

  const isObject = (value) => value !== null && typeof value === "object";
  /** 编号有时写成数、有时写成字，有的后面还连着作者的（<帖子>_<作者>） */
  const number = (value) => {
    const text = String(value ?? "").split("_")[0];
    return NUMBER.test(text) ? text : "";
  };

  /** 一条帖子、快拍、几张里的一张：不往它里面找（正文的样子和评论很像） */
  const isMedia = (value) => typeof value.media_type === "number" && ("image_versions2" in value || "code" in value || "carousel_media" in value);
  const isPost = (value) => typeof value.code === "string" && CODE.test(value.code) && Number.isInteger(value.taken_at) && isObject(value.user)
    && typeof value.user.username === "string";
  const isComment = (value) => typeof value.text === "string" && number(value.pk ?? value.id) && isObject(value.user) && typeof value.user.username === "string"
    && ["comment_like_count", "child_comment_count", "parent_comment_id"].some((key) => key in value);

  function addPost(post, from) {
    if (post.product_type === "story") return;
    if (from.ad || post.product_type === "ad") {
      ads.add(post.code);
      return;
    }
    // 写在页面里的是一开始那份，请求要来的更新
    if (from.embedded && posts.has(post.code)) return;
    keep(posts, post.code, post);
  }

  function addComment(comment, from) {
    if (!from.owner) return;
    const known = comments.get(from.owner) || new Map();
    const parent = comment.parent_comment_id ?? from.parent;
    const id = number(comment.pk ?? comment.id);
    if (from.embedded && known.has(id)) return;
    known.set(id, parent && number(parent) !== id ? { ...comment, parent_comment_id: parent } : comment);
    keep(comments, from.owner, known);
  }

  /** 从一份数据里找出所有帖子和评论。from：这些评论是哪条帖子的（owner）、回的是哪条评论（parent）、是不是广告、是不是写在页面里的 */
  function collect(value, from, depth = 0) {
    if (depth > 60 || !isObject(value)) return;
    if (Array.isArray(value)) {
      for (const child of value) collect(child, from, depth + 1);
      return;
    }
    if (isMedia(value)) {
      if (isPost(value)) addPost(value, from);
      return;
    }
    let inside = from;
    if (isComment(value)) {
      addComment(value, from);
      inside = { ...from, parent: value.pk ?? value.id };
    }
    for (const [key, child] of Object.entries(value)) collect(child, key === "ad" && isObject(child) ? { ...inside, ad: true } : inside, depth + 1);
  }

  /** 一份回话有时是好几段，一行一段；开头可能有一句防别的网站拿去跑的 for (;;); */
  function segments(text) {
    const body = text.replace(/^\s*for\s*\(;;\);/, "");
    try {
      return [JSON.parse(body)];
    } catch {
      return body.split("\n").flatMap((line) => {
        try {
          return line.trim() ? [JSON.parse(line)] : [];
        } catch {
          return [];
        }
      });
    }
  }

  /** 这一问带着什么（正文里的 variables，也可能写在地址后面） */
  function variablesOf(url, sent) {
    try {
      const form = typeof sent === "string" || sent instanceof URLSearchParams ? new URLSearchParams(sent) : sent instanceof FormData ? sent : null;
      const written = form?.get("variables") || url.searchParams.get("variables");
      const variables = written ? JSON.parse(written) : null;
      return isObject(variables) ? variables : {};
    } catch {
      return {};
    }
  }

  /** 评论是哪条帖子的：问的时候写着帖子的数字编号；没写就是网址上开着的那一条 */
  function ownerOf(url, variables, page) {
    const asked = number(variables.media_id ?? variables.mediaId ?? /\/media\/(\d+)/.exec(url.pathname)?.[1]);
    const code = codeOf(page);
    return asked ? `n${asked}` : code ? `c${code}` : "";
  }

  function read(request, body) {
    const text = typeof body === "string" ? body : isObject(body) ? JSON.stringify(body) : "";
    if (!WORTH.test(text)) return;
    const variables = variablesOf(request.url, request.sent);
    const from = { owner: ownerOf(request.url, variables, request.page), parent: variables.parent_comment_id ?? null, ad: false, embedded: false };
    for (const one of segments(text)) collect(one, from);
  }

  function requestOf(address, sent) {
    const url = new URL(String(address || ""), location.href);
    return API.test(url.pathname) ? { url, sent, page: location.href } : null;
  }

  const originalOpen = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function himindOpen(method, url, ...rest) {
    this.__himindUrl = url;
    return originalOpen.call(this, method, url, ...rest);
  };
  const originalSend = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.send = function himindSend(body) {
    try {
      const request = requestOf(this.__himindUrl, body);
      if (request) {
        this.addEventListener("load", () => {
          try {
            read(request, this.responseType === "" || this.responseType === "text" ? this.responseText : this.response);
          } catch {
            // 格式变了：这次不收，网页照常
          }
        }, { once: true });
      }
    } catch {
      // 同上
    }
    return originalSend.call(this, body);
  };

  const originalFetch = globalThis.fetch;
  if (typeof originalFetch === "function") {
    globalThis.fetch = function himindFetch(input, options, ...rest) {
      const answer = originalFetch.call(this, input, options, ...rest);
      try {
        const request = requestOf(input?.url ?? input, options?.body);
        // 自己接着看的那一份出错，不变成网页的报错
        if (request) answer.then((response) => response.clone().text()).then((text) => read(request, text)).catch(() => {});
      } catch {
        // 同上
      }
      return answer;
    };
  }

  const first = codeOf(location.href);
  const scanned = new WeakSet();

  /** 写在页面里的第一屏：要的时候才拆，拆过的不再拆 */
  function scan() {
    for (const script of document.querySelectorAll('script[type="application/json"]')) {
      if (scanned.has(script)) continue;
      const text = script.textContent || "";
      try {
        if (WORTH.test(text)) collect(JSON.parse(text), { owner: first && `c${first}`, parent: null, ad: false, embedded: true });
        scanned.add(script);
      } catch {
        // 还在往下载入、只有半截的下回再看；载完了还拆不开的不再看
        if (document.readyState !== "loading") scanned.add(script);
      }
    }
  }

  function trimmed(value, name) {
    if (Array.isArray(value)) return value.map((one) => trimmed(one, name));
    if (!isObject(value)) return value;
    const wanted = WANTED[name];
    const kept = {};
    for (const [key, child] of Object.entries(value)) {
      if (child !== null && (!wanted || wanted.includes(key))) kept[key] = trimmed(child, key);
    }
    return kept;
  }

  function answer(code) {
    const post = posts.get(code);
    if (!post) return "null";
    const all = new Map([...(comments.get(`c${code}`) || []), ...(comments.get(`n${number(post.pk ?? post.id)}`) || [])]);
    return JSON.stringify({ media: trimmed(post, "media"), comments: trimmed([...all.values()], "comments") });
  }

  document.addEventListener(ASK, (event) => {
    let detail = "null";
    try {
      const asked = typeof event.detail === "string" ? event.detail : "";
      const brief = asked.startsWith("?");
      const code = brief ? asked.slice(1) : asked;
      if (CODE.test(code)) {
        scan();
        detail = !brief ? answer(code) : posts.has(code) ? "yes" : ads.has(code) ? "ad" : "null";
      }
    } catch {
      detail = "null";
    }
    document.dispatchEvent(new CustomEvent(ANSWER, { detail }));
  });

  for (const name of ["pushState", "replaceState"]) {
    const original = globalThis.history?.[name];
    if (typeof original !== "function") continue;
    globalThis.history[name] = function himindMoved(...args) {
      const result = original.apply(this, args);
      document.dispatchEvent(new CustomEvent(MOVED));
      return result;
    };
  }
})();
