(() => {
  "use strict";

  // 小红书笔记（小红书这条线第 02 张）：认地址里的笔记编号、向页面那一层要这一篇（页面数据.js）、拼收件请求。
  // 交给 himind 的 raw 是页面笔记表里这一篇的 { note, comments } 原样（只带这一篇自己的分享凭证，别的在页面那一层就去掉了），
  // himind 后台照它读（XhsNote），原文链接照这一篇的编号和凭证拼。
  // 不从界面上扒字、不另外向小红书要东西：评论只有页面上已经加载的。
  const protocol = globalThis.HimindProtocol;
  const SOURCE = "xhs";
  const HOST = "https://www.xiaohongshu.com";
  const ASK = "himind-xhs-ask";
  const ANSWER = "himind-xhs-note";
  const ID = /^[0-9a-f]{24}$/;
  // 笔记在这些地址下面：发现页点开的那一层（/explore/<编号>）、老的分享地址、搜索结果；作者主页里点开的是 /user/profile/<用户编号>/<编号>
  // （用户编号也是 24 位，/user/profile/<用户编号> 是作者主页，不是笔记）
  const PLACES = ["explore", "discovery/item", "search_result"];
  const PROFILE = /^user\/profile\/[0-9a-zA-Z]{1,40}$/;
  const TEXT = Object.freeze({
    missing: "没有读到这篇笔记：可能已被删除、需要登录或验证。刷新页面后再试",
    noVideo: "这篇视频笔记的视频还没加载出来，刷新页面后再试",
    noImages: "这篇笔记的图片还没加载出来，刷新页面后再试",
  });

  /** 地址里的笔记编号；不是笔记的地址是 null */
  function noteIdOf(url) {
    let path;
    try {
      path = new URL(url).pathname;
    } catch {
      return null;
    }
    const parts = path.split("/").filter(Boolean);
    const last = parts.at(-1) || "";
    if (!ID.test(last)) return null;
    const before = parts.slice(0, -1).join("/");
    return PLACES.includes(before) || PROFILE.test(before) ? last : null;
  }

  /** 这一篇的网址（不带分享凭证；himind 里「在浏览器打开原文」用的是后台照 raw 里的凭证拼的那个） */
  const noteUrl = (id) => `${HOST}/explore/${id}`;

  /** 问存过没有、收件时带上的这一页的地址：只留路径，分享凭证这些去掉 */
  function pageUrl(url) {
    try {
      const parsed = new URL(url);
      return parsed.origin + parsed.pathname;
    } catch {
      return "";
    }
  }

  /** 向页面那一层要这一篇：{ note, comments }；页面里没有是 null（同步，见 页面数据.js） */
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
      return data && typeof data === "object" && data.note ? data : null;
    } catch {
      return null;
    }
  }

  /** 是不是视频笔记（第 06 张）：视频在 note.video.media.stream 里，按编码分几组、每组几档，himind 后台照它挑（XhsVideo） */
  const isVideo = (data) => data?.note?.type === "video";
  const hasStreams = (note) => Object.values(note?.video?.media?.stream ?? {}).some((group) => Array.isArray(group) && group.length > 0);

  /** 地址里的分享凭证（从发现页、搜索、作者主页点开的都带着）；没有是空字符串 */
  function tokenOf(url) {
    try {
      return new URL(url).searchParams.get("xsec_token") || "";
    } catch {
      return "";
    }
  }

  /** 这一篇自己没带分享凭证时，用地址里的那个补上（himind 拼原文链接要它，只认 note.xsecToken 这一处） */
  function withToken(data, url) {
    const token = tokenOf(url);
    return data.note.xsecToken || !token ? data : { ...data, note: { ...data.note, xsecToken: token } };
  }

  /** 交给保存流程的：拿到的这一篇拼成收件请求；有问题的说清原因 */
  function prepare(data, id, action, url, capturedAt) {
    if (!data || data.note?.noteId !== id) return { problem: TEXT.missing };
    if (isVideo(data) && !hasStreams(data.note)) return { problem: TEXT.noVideo };
    if (!Array.isArray(data.note.imageList) || !data.note.imageList.length) return { problem: TEXT.noImages };
    const name = String(data.note.user?.nickname || "").trim();
    return {
      key: id,
      memberIds: [id],
      payload: protocol.makeCollect({
        source: SOURCE,
        kind: "note",
        action,
        pageUrl: pageUrl(url),
        rootId: id,
        rootUrl: noteUrl(id),
        raw: withToken(data, url),
        capturedAt,
      }),
      savedText: name ? `已保存「${name}」的笔记` : "已保存这篇笔记",
      updatedText: "已重新抓取这篇笔记",
    };
  }

  globalThis.HimindXhsNote = Object.freeze({ SOURCE, TEXT, ask, noteIdOf, noteUrl, pageUrl, prepare });
})();
