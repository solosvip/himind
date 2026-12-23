(() => {
  "use strict";

  // 抖音作品（抖音这条线第 02 张）：认地址里的作品编号、向页面那一层要这一条（页面数据.js）、拼收件请求。
  // 交给 himind 的 raw 是页面自己要来的 { aweme, comments } 原样，himind 后台照它读（DouyinAweme）。
  // 不从界面上扒字、不另外向抖音要东西：评论只有页面上已经加载的。图文作品（第 06 张）说 note、原文是 /note/ 那一页，
  // 直接打开的图文页的作品是页面流里改写过来的（页面流.js），和列表里的一个样子。
  const protocol = globalThis.HimindProtocol;
  const SOURCE = "douyin";
  const HOST = "https://www.douyin.com";
  const ASK = "himind-douyin-ask";
  const ANSWER = "himind-douyin-aweme";
  const ID = /^\d{8,25}$/;
  const TEXT = Object.freeze({
    missing: "没有读到这条作品：可能已被删除、需要登录或验证。刷新页面后再试",
    noImages: "这条图文作品的图还没加载出来，刷新页面后再试",
    noVideo: "这条作品的视频还没加载出来，刷新页面后再试",
  });

  /** 直接打开的作品页：视频（/video/<编号>）、图文（/note/<编号>）地址里的编号和是哪种；别的页面是 null
   * （点开的那一层、推荐往下刷的编号从页面上当前在放的那一条认） */
  function directOf(url) {
    let parts;
    try {
      parts = new URL(url).pathname.split("/").filter(Boolean);
    } catch {
      return null;
    }
    if (parts.length !== 2 || !ID.test(parts[1])) return null;
    return parts[0] === "video" ? { id: parts[1], kind: "video" } : parts[0] === "note" ? { id: parts[1], kind: "note" } : null;
  }

  /** 这一条的网址：直接打开作品页的那个，图文作品是 /note/ */
  const awemeUrl = (id, photos = false) => `${HOST}/${photos ? "note" : "video"}/${id}`;

  /** 问存过没有、收件时带上的这一页的地址：只留路径和点开的那一条（modal_id），别的参数去掉 */
  function pageUrl(url) {
    try {
      const parsed = new URL(url);
      const modal = parsed.searchParams.get("modal_id");
      return parsed.origin + parsed.pathname + (modal && ID.test(modal) ? `?modal_id=${modal}` : "");
    } catch {
      return "";
    }
  }

  /** 向页面那一层要这一条：{ aweme, comments }；页面没拿到是 null（同步，见 页面数据.js） */
  function ask(doc, id) {
    let answer = null;
    const listen = (event) => {
      answer = typeof event.detail === "string" ? event.detail : null;
    };
    doc.addEventListener(ANSWER, listen);
    try {
      doc.dispatchEvent(new CustomEvent(ASK, { detail: id }));
    } finally {
      doc.removeEventListener(ANSWER, listen);
    }
    try {
      const data = answer ? JSON.parse(answer) : null;
      return data && typeof data === "object" && data.aweme ? data : null;
    } catch {
      return null;
    }
  }

  /** 每张图都读得出地址 */
  const imagesReady = (images) => images.every((one) => typeof one?.url_list?.[0] === "string" && one.url_list[0].startsWith("http"));

  /** 交给保存流程的：拿到的这一条拼成收件请求；有问题的说清原因 */
  function prepare(data, id, action, url, capturedAt) {
    const aweme = data?.aweme;
    if (!aweme || aweme.aweme_id !== id) return { problem: TEXT.missing };
    const photos = Array.isArray(aweme.images) && aweme.images.length > 0;
    if (photos && !imagesReady(aweme.images)) return { problem: TEXT.noImages };
    if (!photos && !String(aweme.video?.play_addr?.uri || "").trim()) return { problem: TEXT.noVideo };
    const name = String(aweme.author?.nickname || "").trim();
    const what = photos ? "图文" : "视频";
    return {
      key: id,
      memberIds: [id],
      payload: protocol.makeCollect({
        source: SOURCE,
        kind: photos ? "note" : "video",
        action,
        pageUrl: pageUrl(url),
        rootId: id,
        rootUrl: awemeUrl(id, photos),
        raw: { aweme, comments: Array.isArray(data.comments) ? data.comments : [] },
        capturedAt,
      }),
      savedText: name ? `已保存「${name}」的${what}` : `已保存这条${what}`,
      updatedText: `已重新抓取这条${what}`,
    };
  }

  globalThis.HimindDouyinAweme = Object.freeze({ ID, SOURCE, TEXT, ask, awemeUrl, directOf, pageUrl, prepare });
})();
