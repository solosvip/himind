(() => {
  "use strict";

  // YouTube 视频（YouTube这条线第 04 张）：认地址里的视频编号、向页面那一层要这一条（页面数据.js，要字幕得等播放器，所以是异步的）、拼收件请求。
  // 交给 himind 的 raw 是 { video, captions }，字段照后台 YouTubeVideo 开头写的：页面那一层交来的是 YouTube 自己的几份原样，
  // 这里挑出要的拼好。评论不存（2026-12-17 用户在问答台 4d61 定的；后台收评论的本事留着，这里不交）。不从界面上扒字、不另外向 YouTube 要东西。
  // 直播中、还没开播的不存；放不了的（私密、会员专享、要登录确认年龄）说清原因。字幕没要到照样存，提示可以重新抓取。
  const protocol = globalThis.HimindProtocol;
  const SOURCE = "youtube";
  const HOST = "https://www.youtube.com";
  const ASK = "himind-youtube-ask";
  const ANSWER = "himind-youtube-answer";
  const ID = /^[A-Za-z0-9_-]{11}$/;
  /** 等页面那一层答多久（要字幕时播放器最多等 8 秒，留点富余） */
  const WAIT = 12000;
  const TEXT = Object.freeze({
    missing: "这个视频还没读到，稍等一下再点；一直不行就刷新页面",
    live: "直播中、还没开播的视频先不存，直播结束后再存",
    unplayable: "这个视频现在放不了，存不了",
    noCaptions: "，字幕没取到，过会儿点一下重新抓取",
  });

  /** 地址里的视频编号和是不是 Shorts：视频页 /watch?v=，Shorts /shorts/<编号>；别的页面是 null */
  function directOf(url) {
    try {
      const parsed = new URL(url);
      if (parsed.pathname === "/watch") {
        const id = parsed.searchParams.get("v");
        return id && ID.test(id) ? { id, shorts: false } : null;
      }
      const id = parsed.pathname.match(/^\/shorts\/([^/?#]+)\/?$/)?.[1];
      return id && ID.test(id) ? { id, shorts: true } : null;
    } catch {
      return null;
    }
  }

  const watchUrl = (id) => `${HOST}/watch?v=${id}`;

  /** 问存过没有、收件时带上的这一页的地址：视频页只留 v，Shorts 只留路径 */
  function pageUrl(url) {
    const found = directOf(url);
    if (!found) return "";
    return found.shorts ? `${HOST}/shorts/${found.id}` : watchUrl(found.id);
  }

  let asks = 0;
  /** 向页面那一层要这一条（captions 要不要字幕）；页面没有这一条、等太久是 null */
  function ask(doc, id, { captions = false, wait = WAIT } = {}) {
    asks += 1;
    const mine = asks;
    return new Promise((resolve) => {
      let timer = 0;
      const listen = (event) => {
        let reply = null;
        try {
          reply = JSON.parse(String(event.detail));
        } catch {
          return;
        }
        if (reply?.ask !== mine) return;
        doc.removeEventListener(ANSWER, listen);
        clearTimeout(timer);
        resolve(reply.data && typeof reply.data === "object" ? reply.data : null);
      };
      doc.addEventListener(ANSWER, listen);
      timer = setTimeout(() => {
        doc.removeEventListener(ANSWER, listen);
        resolve(null);
      }, wait);
      doc.dispatchEvent(new CustomEvent(ASK, { detail: JSON.stringify({ ask: mine, video: id, captions }) }));
    });
  }

  const number = (value) => {
    const parsed = Number(value);
    return Number.isFinite(parsed) && parsed >= 0 ? Math.round(parsed) : null;
  };

  /** 频道地址里 @ 后面那段（http://www.youtube.com/@TED → TED）；没有是空的 */
  function handleOf(url) {
    const found = String(url || "").match(/\/@([^/?#]+)/)?.[1];
    if (!found) return "";
    try {
      return decodeURIComponent(found);
    } catch {
      return found;
    }
  }

  /** 交给保存流程的：拿到的这一条拼成收件请求；有问题的说清原因 */
  function prepare(data, id, action, url, capturedAt) {
    const details = data?.videoDetails;
    if (!details || details.videoId !== id) return { problem: TEXT.missing };
    if (details.isLive === true || details.isUpcoming === true) return { problem: TEXT.live };
    if (data.playability?.status && data.playability.status !== "OK") {
      const why = String(data.playability.reason || "").trim();
      return { problem: why ? `${TEXT.unplayable}：${why}` : TEXT.unplayable };
    }
    const micro = data.microformat || {};
    const published = Date.parse(micro.publishDate || micro.uploadDate || "");
    const thumbnails = Array.isArray(details.thumbnail?.thumbnails) ? details.thumbnail.thumbnails : [];
    const shorts = directOf(url)?.shorts === true;
    const video = {
      id, title: String(details.title || ""), description: String(details.shortDescription || ""),
      channel_id: String(details.channelId || ""), channel: String(details.author || ""), handle: handleOf(micro.ownerProfileUrl),
      avatar: String(data.next?.avatar || ""), duration: number(details.lengthSeconds), views: number(details.viewCount),
      category: String(micro.category || ""), language: String(data.language || ""),
      thumbnail: String(thumbnails.at(-1)?.url || ""), width: number(data.size?.width) ?? 0, height: number(data.size?.height) ?? 0,
      embeddable: data.playability?.embeddable !== false, shorts, chapters: Array.isArray(data.next?.chapters) ? data.next.chapters : [],
      has_captions: data.hasCaptions === true,
    };
    if (Number.isFinite(published)) video.published = published;
    if (Number.isSafeInteger(data.next?.likes)) video.likes = data.next.likes;
    const raw = { video };
    const captions = data.captions;
    if (captions && Array.isArray(captions.events)) {
      raw.captions = { language: String(captions.language || ""), kind: captions.kind === "auto" ? "auto" : "manual",
        name: String(captions.name || ""), events: captions.events };
    }
    const name = video.channel.trim();
    const lost = video.has_captions && !raw.captions ? TEXT.noCaptions : "";
    return {
      key: id,
      memberIds: [id],
      payload: protocol.makeCollect({
        source: SOURCE, kind: "video", action, pageUrl: pageUrl(url), rootId: id, rootUrl: watchUrl(id), raw, capturedAt,
      }),
      savedText: (name ? `已保存「${name}」的视频` : "已保存这个视频") + lost,
      updatedText: "已重新抓取这个视频" + lost,
    };
  }

  globalThis.HimindYouTubeVideo = Object.freeze({ ID, SOURCE, TEXT, ask, directOf, pageUrl, prepare, watchUrl });
})();
