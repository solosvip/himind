(() => {
  "use strict";

  // Reddit 帖子（Reddit这条线第 02 张）：认帖子页地址里的编号，从页面上的 shreddit-post、shreddit-comment 读这一篇，拼收件请求。
  // 交给 himind 的 raw 是 { post, comments }，字段照后台 RedditPost 开头写的。标题、作者、时间这些从属性读，不从页面上的字读
  // （翻译插件会往字里塞中文、改网页标题）；原帖、评论的字用 原文记录.js 记下的原样，没记下的现取、去掉翻译插件塞的块。
  // 不另外向 Reddit 要东西、不替用户点开「more replies」：页面上显示的评论存下，没展开的记一个数。
  // 列表里（版块、首页）存的只有帖子，评论要点开帖子再点一下（重新抓取）补上。
  const protocol = globalThis.HimindProtocol;
  const originals = globalThis.HimindRedditOriginals;
  const SOURCE = "reddit";
  const HOST = "https://www.reddit.com";
  const ID = /^[a-z0-9]{1,16}$/;
  const WORD = /^[A-Za-z0-9_-]{1,64}$/;
  // 翻译插件（沉浸式翻译）塞进来的块；只显示译文时原文的 <p> 上带 data-imt-translation-only
  const ADDED = "[class*='immersive-translate'], font.notranslate";
  const SWAPPED = "[data-imt-translation-only]";
  const TEXT = Object.freeze({
    missing: "这篇帖子还没读到，稍等一下再点；一直不行就刷新页面",
    deleted: "作者已经删了这篇帖子，存不了",
    removed: "这篇帖子被版主或 Reddit 移除了，存不了",
    translated: "页面上的字已被翻译插件换成中文、原文没记下，刷新页面后再存",
    noAuthor: "这篇帖子的作者已注销，存不了",
  });

  /** 帖子页地址里的编号（/r/版块/comments/编号/…、/user/名字/comments/编号/…）；别的页面是 null */
  function directOf(url) {
    try {
      const parsed = new URL(url);
      const found = parsed.pathname.match(/^\/(?:r|u|user)\/[^/]+\/comments\/([a-z0-9]+)(?:\/|$)/i)?.[1]?.toLowerCase();
      return found && ID.test(found) ? found : null;
    } catch {
      return null;
    }
  }

  /** 问存过没有、收件时带上的这一页的地址：帖子页只留到编号后面那段（不带 ?、#），别的页面原样去掉 ?、# */
  function pageUrl(url) {
    try {
      const parsed = new URL(url);
      return parsed.origin + parsed.pathname;
    } catch {
      return "";
    }
  }

  const strip = (value, prefix) => (String(value || "").startsWith(prefix) ? String(value).slice(prefix.length) : String(value || ""));
  const https = (value) => {
    try {
      const parsed = new URL(String(value || ""));
      return parsed.protocol === "https:" ? parsed.href : null;
    } catch {
      return null;
    }
  };
  const integer = (value) => {
    if (value === null || value === undefined || String(value).trim() === "") return null;
    const parsed = Number(value);
    return Number.isFinite(parsed) ? Math.round(parsed) : null;
  };

  /** Reddit 的时间写成 2026-12-15T15:18:11.608000+0000（微秒、时区不带冒号），转成毫秒；读不懂是 null */
  function millis(text) {
    const found = String(text || "").match(/^(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2})(?:\.(\d+))?(Z|[+-]\d{2}:?\d{2})?$/);
    if (!found) return null;
    const fraction = (found[2] || "").padEnd(3, "0").slice(0, 3);
    const zone = !found[3] || found[3] === "Z" ? "Z" : found[3].replace(/^([+-]\d{2}):?(\d{2})$/, "$1:$2");
    const parsed = Date.parse(`${found[1]}.${fraction}${zone}`);
    return Number.isFinite(parsed) ? parsed : null;
  }

  /** 一块字现在的样子去掉翻译插件塞的块，序列化成 XHTML；只显示译文、原文已经没了的是 null */
  function cleaned(block) {
    if (block.matches(SWAPPED) || block.querySelector(SWAPPED)) return null;
    const copy = block.cloneNode(true);
    copy.querySelectorAll(ADDED).forEach((node) => node.remove());
    for (const node of [copy, ...copy.querySelectorAll("*")]) {
      for (const name of node.getAttributeNames()) if (name.startsWith("data-imt")) node.removeAttribute(name);
    }
    return new XMLSerializer().serializeToString(copy);
  }

  /** 一块字的原文：记下的优先，没记下的现取；都没有是 null */
  const original = (block) => (block ? originals.of(block.id) ?? cleaned(block) : null);

  /**
   * 动图帖（第 08 张）：页面上用 shreddit-player 放 preview.redd.it 把 gif 转好的 mp4（src，带 s= 签名），poster 是它的静态图，
   * 照推文的动图那样交这段 mp4。播放器没写宽高：照它在放的画面量，还没放就照静态图，都没好是 0（himind 先照 16:9 画）。
   */
  function gifClip(post, type) {
    if (type !== "gif") return null;
    const player = post.querySelector("shreddit-player");
    const url = https(player?.getAttribute("src"));
    if (!url) return null;
    const screen = player.shadowRoot?.querySelector("video");
    const still = player.querySelector("img");
    const [width, height] = screen?.videoWidth ? [screen.videoWidth, screen.videoHeight]
      : still?.naturalWidth ? [still.naturalWidth, still.naturalHeight] : [0, 0];
    const found = { url, width, height };
    const poster = https(player.getAttribute("poster"));
    if (poster) found.poster = poster;
    return found;
  }

  /** 帖子里的图：一张图是 content-href（i.redd.it 的原图），几张图是 gallery-carousel 里每张的原图；宽高照页面上缩略图的（比例对） */
  function images(post, type) {
    const sized = (img) => ({ width: integer(img?.getAttribute("width")) ?? 0, height: integer(img?.getAttribute("height")) ?? 0 });
    if (type === "image") {
      const url = https(post.getAttribute("content-href"));
      return url ? [{ url, ...sized(post.querySelector("img#post-image")) }] : [];
    }
    if (type !== "gallery") return [];
    const pages = [...post.querySelectorAll("gallery-carousel li[slot^='page-']")];
    return pages.map((page) => {
      const imgs = [...page.querySelectorAll("img")];
      const full = imgs.map((img) => https(img.getAttribute("src"))).find((src) => src?.startsWith("https://i.redd.it/"));
      const preview = imgs.find((img) => img.getAttribute("width") && img.getAttribute("height"));
      const caption = page.querySelector("figcaption")?.textContent.trim() || "";
      return full ? { url: full, ...sized(preview), ...(caption ? { caption } : {}) } : null;
    }).filter(Boolean);
  }

  /** 视频帖：v.redd.it 的视频编号、封面、秒数、最大那一档的宽高（带签名的播放地址不要） */
  function video(post, type) {
    if (type !== "video") return null;
    const id = https(post.getAttribute("content-href"))?.match(/^https:\/\/v\.redd\.it\/([A-Za-z0-9]+)\/?$/)?.[1];
    if (!id) return null;
    const player = post.querySelector("shreddit-player, shreddit-player-2");
    let packaged = null;
    try {
      packaged = JSON.parse(player?.getAttribute("packaged-media-json") || "null");
    } catch {
      packaged = null;
    }
    const mp4s = packaged?.playbackMp4s;
    const sizes = (Array.isArray(mp4s?.permutations) ? mp4s.permutations : []).map((one) => one?.source?.dimensions).filter(Boolean);
    const biggest = sizes.at(-1) || {};
    const found = { id, width: integer(biggest.width) ?? 0, height: integer(biggest.height) ?? 0 };
    const poster = https(player?.getAttribute("poster"));
    if (poster) found.poster = poster;
    const seconds = integer(mp4s?.duration);
    if (seconds !== null && seconds >= 0) found.duration = seconds;
    return found;
  }

  /** 一条评论下面页面上没展开的回复有几条（「3 more replies」）；只写「More replies」没写数的不算 */
  function more(comment) {
    const links = [...comment.children].filter((child) => ["children", "more-comments-permalink"].includes(child.getAttribute("slot")));
    for (const link of links) {
      const count = integer(link.textContent.match(/(\d+)\s+more\s+repl/i)?.[1]);
      if (count) return count;
    }
    return 0;
  }

  /** 页面上显示的这一篇的评论，照页面先后平铺；读不到字的（被删的）跳过 */
  function comments(doc, postId) {
    const found = [];
    for (const comment of doc.querySelectorAll(`shreddit-comment[postid="t3_${postId}"]`)) {
      const id = strip(comment.getAttribute("thingid"), "t1_");
      const author = comment.getAttribute("author") || "";
      if (!ID.test(id) || !WORD.test(author)) continue;
      const block = comment.querySelector(`[id="t1_${id}-post-rtjson-content"]`);
      const body = original(block);
      if (!body) continue;
      const one = { id, author, body, more: more(comment) };
      const parent = strip(comment.getAttribute("parentid"), "t1_");
      if (ID.test(parent)) one.parent = parent;
      const avatar = https(comment.getAttribute("avatar"));
      if (avatar) one.avatar = avatar;
      const created = millis(comment.getAttribute("created"));
      if (created !== null) one.created = created;
      const score = integer(comment.getAttribute("score"));
      if (score !== null) one.score = score;
      found.push(one);
    }
    return found;
  }

  /**
   * 删了、移除了（第 07 张）：作者删的 shreddit-post 带 deleted 属性（不是 is-deleted，2026-12-18 从 Reddit 页面代码里读的）；
   * 移除的 shadow 外塞了 slot=post-removed-banner 的块，或 moderation-verdict、item-state 写着 REMOVED、SPAM。
   * 真页面上没碰到过删了、移除了的例子，几样都认；别的写法（UNMODERATED、APPROVED……）照常存。
   */
  function gone(post) {
    const state = `${post.getAttribute("item-state") || ""} ${post.getAttribute("moderation-verdict") || ""}`;
    if (post.hasAttribute("deleted") || /DELETED/i.test(state)) return TEXT.deleted;
    if (post.querySelector("[slot='post-removed-banner']") || /REMOVED|SPAM/i.test(state)) return TEXT.removed;
    return null;
  }

  /** 转帖（第 07 张）：content-href 是原帖的地址（/r/原版块/comments/原编号/…）；交 link 原帖的地址、crosspost 原帖在哪个版块 */
  function crosspost(post) {
    let path = "";
    try {
      const parsed = new URL(post.getAttribute("content-href") || "", HOST);
      if (parsed.origin === HOST) path = parsed.pathname;
    } catch {
      return null;
    }
    const found = path.match(/^\/(r|u|user)\/([A-Za-z0-9_-]{1,64})\/comments\/[a-z0-9]{1,16}\//i);
    return found ? { link: HOST + path, crosspost: `${found[1] === "r" ? "r" : "u"}/${found[2]}` } : null;
  }

  /** 页面上这一篇的 shreddit-post；没有是 null */
  const postOf = (doc, id) => doc.querySelector(`shreddit-post[id="t3_${CSS.escape(id)}"]`);

  /** 交给保存流程的：页面上这一篇拼成收件请求；有问题的说清原因 */
  function prepare(doc, id, action, url, capturedAt) {
    const post = postOf(doc, id);
    if (!post) return { problem: TEXT.missing };
    const why = gone(post);
    if (why) return { problem: why };
    const title = (post.getAttribute("post-title") || "").trim();
    const created = millis(post.getAttribute("created-timestamp"));
    const permalink = post.getAttribute("permalink") || "";
    if (!title || created === null || !permalink.includes(`/comments/${id}/`)) return { problem: TEXT.missing };
    const author = post.getAttribute("author") || "";
    if (!WORD.test(author)) return { problem: TEXT.noAuthor };
    const type = post.getAttribute("post-type") || "text";
    const block = post.querySelector(`[id="t3_${id}-post-rtjson-content"]`);
    const body = block ? original(block) : "";
    if (body === null) return { problem: TEXT.translated };
    const found = {
      id, title, author, created, permalink, type, body,
      subreddit: post.getAttribute("subreddit-prefixed-name") || "",
      language: post.getAttribute("post-language") || "",
    };
    const avatar = https(post.getAttribute("icon"));
    if (avatar) found.avatar = avatar;
    const score = integer(post.getAttribute("score"));
    if (score !== null) found.score = score;
    const ratio = Number(post.getAttribute("upvote-ratio"));
    if (post.getAttribute("upvote-ratio") && Number.isFinite(ratio) && ratio >= 0 && ratio <= 1) found.upvote_ratio = ratio;
    const count = integer(post.getAttribute("comment-count"));
    if (count !== null && count >= 0) found.comment_count = count;
    const flairBlock = post.querySelector("[slot='post-flair']")?.cloneNode(true);
    flairBlock?.querySelectorAll(ADDED).forEach((node) => node.remove());
    const flair = flairBlock?.textContent.replace(/\s+/g, " ").trim();
    if (flair) found.flair = flair;
    if (type === "link") {
      const link = https(post.getAttribute("content-href"));
      if (link) found.link = link;
    }
    if (type === "crosspost" || post.hasAttribute("is-crosspost")) Object.assign(found, crosspost(post));
    const pictures = images(post, type);
    if (pictures.length) found.images = pictures;
    const clip = video(post, type);
    if (clip) found.video = clip;
    const moving = gifClip(post, type);
    if (moving) found.clip = moving;
    // 列表里的那一篇不带评论（页面上也没有）；帖子页带上显示的评论
    const raw = { post: found, comments: directOf(url) === id ? comments(doc, id) : [] };
    const board = found.subreddit;
    return {
      key: id,
      memberIds: [id],
      payload: protocol.makeCollect({
        source: SOURCE, kind: "post", action, pageUrl: pageUrl(url), rootId: id, rootUrl: HOST + permalink, raw, capturedAt,
      }),
      savedText: board ? `已保存 ${board} 的帖子` : "已保存这篇帖子",
      updatedText: "已重新抓取这篇帖子",
    };
  }

  globalThis.HimindRedditPost = Object.freeze({ ID, SOURCE, TEXT, directOf, millis, pageUrl, prepare });
})();
