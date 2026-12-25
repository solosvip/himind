(() => {
  "use strict";

  // Instagram 帖子（Instagram这条线第 05 张）：向页面那一层要这一条（页面数据.js）、看图和视频齐不齐、拼收件请求。
  // 交给 himind 的 raw 是 { media, comments }：网页自己的数据原样，只留要的几样；himind 后台照它读（InsPost）。
  // 不从界面上扒字、不另外向 Instagram 要东西：评论只有页面上已经显示的。
  const protocol = globalThis.HimindProtocol;
  const { codeOf } = globalThis.HimindInsCode;
  const SOURCE = "ins";
  const HOST = "https://www.instagram.com";
  const ASK = "himind-ins-ask";
  const ANSWER = "himind-ins-post";
  const VIDEO = 2;
  const SEVERAL = 8;
  const TEXT = Object.freeze({
    missing: "没有读到这条帖子：可能已被删除或需要登录。刷新页面后再试",
    // 首页、作者主页的格子：网页手里有时只有一张封面
    closed: "页面还没有加载这条帖子的全部内容，请点开后再保存",
    noMedia: "这条帖子的图片或视频还没加载出来，刷新页面后再试",
  });

  /** 问存过没有、收件时带上的这一页的地址：问号后面的（分享的人的记号）不带 */
  function pageUrl(url) {
    try {
      const parsed = new URL(url);
      return parsed.origin + parsed.pathname;
    } catch {
      return "";
    }
  }

  /** 问页面那一层一句，当场就答（同步，见 页面数据.js） */
  function question(doc, detail) {
    let answer = null;
    const listen = (event) => {
      answer = typeof event.detail === "string" ? event.detail : null;
    };
    doc.addEventListener(ANSWER, listen);
    try {
      doc.dispatchEvent(new CustomEvent(ASK, { detail }));
    } finally {
      doc.removeEventListener(ANSWER, listen);
    }
    return answer;
  }

  /** 这一条的数据 { media, comments }；页面没拿到是 null */
  function ask(doc, code) {
    try {
      const data = JSON.parse(question(doc, code) || "null");
      return data && typeof data === "object" && data.media ? data : null;
    } catch {
      return null;
    }
  }

  /** 只问有没有："yes"、"ad"（是广告）、"null"（还不知道） */
  const about = (doc, code) => question(doc, `?${code}`);

  const reachable = (list) => Array.isArray(list) && list.some((one) => typeof one?.url === "string" && one.url.startsWith("http"));
  const isVideo = (one) => one?.media_type === VIDEO || reachable(one?.video_versions);

  /** 每一张都有图、每一段视频都有地址，写着几张就有几张 */
  function complete(media) {
    const several = Array.isArray(media.carousel_media) ? media.carousel_media : [];
    if (media.media_type === SEVERAL && !several.length) return false;
    if (Number.isInteger(media.carousel_media_count) && several.length < media.carousel_media_count) return false;
    return (several.length ? several : [media]).every((one) => (reachable(one?.image_versions2?.candidates) || Boolean(one?.display_uri))
      && (!isVideo(one) || reachable(one.video_versions)));
  }

  /** 打开就存（第 06 张）等不等得及：图和视频齐了；要等评论的，评论也到了（写着一条都没有的不等） */
  const ready = (data, withComments) => Boolean(data?.media) && complete(data.media)
    && (!withComments || data.media.comment_count === 0 || Boolean(data.comments?.length));

  /** 交给保存流程的：拿到的这一条拼成收件请求；有问题的说清原因 */
  function prepare(data, code, action, url, capturedAt) {
    const media = data?.media;
    const open = codeOf(url) === code;
    if (!media || media.code !== code) return { problem: open ? TEXT.missing : TEXT.closed };
    if (!complete(media)) return { problem: open ? TEXT.noMedia : TEXT.closed };
    const name = String(media.user?.full_name || media.user?.username || "").trim();
    const what = !media.carousel_media?.length && isVideo(media) ? "短视频" : "帖子";
    return {
      key: code,
      memberIds: [code],
      payload: protocol.makeCollect({
        source: SOURCE,
        kind: "post",
        action,
        pageUrl: pageUrl(url),
        rootId: code,
        rootUrl: `${HOST}/${media.product_type === "clips" ? "reel" : "p"}/${code}/`,
        raw: { media, comments: Array.isArray(data.comments) ? data.comments : [] },
        capturedAt,
      }),
      savedText: name ? `已保存「${name}」的${what}` : `已保存这条${what}`,
      updatedText: `已重新抓取这条${what}`,
    };
  }

  globalThis.HimindInsPost = Object.freeze({ SOURCE, TEXT, about, ask, pageUrl, prepare, ready });
})();
