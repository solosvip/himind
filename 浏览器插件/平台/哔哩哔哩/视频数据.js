(() => {
  "use strict";

  // 哔哩哔哩视频（哔哩哔哩这条线第 03 张）：认地址里的视频编号和第几集、拿这一条的数据、拼收件请求。
  // 交给 himind 的 raw 是 { videoData, tags, page, captions, comments }，用哔哩哔哩自己的字段名（后台 BiliVideo 开头写着），videoData 只留下用得上的几样。
  // 数据先问页面那一层要（页面数据.js）；换了视频以后页面上那一份可能还是上一条的，就等它换过来；一直不换就自己向哔哩哔哩要一次
  // （公开的读接口，页面自己也用它）。不从界面上扒字。一个 BV 号一条，不管几集；存的时候记下正在看第几集，在封面上存的（第 04 张）没在看，不写。
  // 正开着这一条时，连这一集的字幕（字幕.js）、播放地址（播放地址.js）、已经显示出来的评论（评论.js）一起交；
  // 播放地址单独一格、不在 raw 里；评论一条都没有就不写，后台留着上一回的。
  const protocol = globalThis.HimindProtocol;
  const SOURCE = "bili";
  const HOST = "https://www.bilibili.com";
  const API = "https://api.bilibili.com/x";
  const ASK = "himind-bili-ask";
  const ANSWER = "himind-bili-answer";
  /** 等页面换过来最多等多久、隔多久看一次 */
  const WAIT = 2400;
  const STEP = 300;
  const TEXT = Object.freeze({ missing: "这个视频还没读到，稍等一下再点；一直不行就刷新页面" });

  /** 视频页地址里的编号和第几集：/video/BV…（老链接是 /video/av…）；别的页面（番剧、课程、首页）是 null */
  function directOf(url) {
    try {
      const parsed = new URL(url);
      const id = parsed.pathname.match(/^\/video\/(BV[A-Za-z0-9]{10}|av\d{1,18})\/?$/)?.[1];
      if (!id) return null;
      const page = Number(parsed.searchParams.get("p"));
      const old = id.startsWith("av");
      return { bvid: old ? "" : id, aid: old ? Number(id.slice(2)) : 0, page: Number.isSafeInteger(page) && page > 1 ? page : 1 };
    } catch {
      return null;
    }
  }

  const watchUrl = (bvid) => `${HOST}/video/${bvid}`;

  /** 问存过没有、收件时带上的这一页的地址：只留编号和第几集，跟踪参数不带 */
  function pageUrl(url) {
    const found = directOf(url);
    if (!found) return "";
    const base = watchUrl(found.bvid || `av${found.aid}`);
    return found.page > 1 ? `${base}?p=${found.page}` : base;
  }

  let asks = 0;
  /** 问页面那一层，当场回；full 要整份视频数据，play、captions 要这一集（cid）的播放地址、字幕单子，
   *  comments 要这一条（{ type, oid }）的评论，item 要列表里这个编号的动态，feed 要列表里每一条是什么。没人答是 null */
  function ask(doc, { full = false, play = 0, captions = 0, comments = null, item = "", feed = false } = {}) {
    asks += 1;
    const mine = asks;
    let reply = null;
    const listen = (event) => {
      try {
        const got = JSON.parse(String(event.detail));
        if (got?.ask === mine) reply = got;
      } catch {
        // 不是我们的回话
      }
    };
    doc.addEventListener(ANSWER, listen);
    const asked = { ask: mine, full, ...(play && { play }), ...(captions && { captions }), ...(comments && { comments }),
      ...(item && { item }), ...(feed && { feed }) };
    doc.dispatchEvent(new CustomEvent(ASK, { detail: JSON.stringify(asked) }));
    doc.removeEventListener(ANSWER, listen);
    return reply;
  }

  const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

  /** 网页上的东西来得比地址慢：隔一会儿看一次（look），看到了就回；最多等 wait，还没有是 null */
  async function soon(look, { wait = WAIT, step = STEP } = {}) {
    for (let waited = 0; ; waited += step) {
      const found = look();
      if (found || waited >= wait) return found || null;
      await pause(step);
    }
  }

  async function get(fetcher, path) {
    const response = await fetcher(`${API}${path}`, { credentials: "include" });
    const body = await response.json();
    return body?.code === 0 ? body.data : null;
  }

  /** 这一条的 { videoData, tags }：页面上那一份编号对得上就用；等不到自己要一次。都拿不到是 null */
  async function read(doc, bvid, { fetcher = globalThis.fetch.bind(globalThis), wait = WAIT, step = STEP } = {}) {
    const here = () => {
      const reply = ask(doc, { full: true });
      return reply?.videoData && reply.bvid === bvid ? { videoData: reply.videoData, tags: reply.tags } : null;
    };
    const shown = await soon(here, { wait, step });
    if (shown) return shown;
    try {
      const query = `?bvid=${encodeURIComponent(bvid)}`;
      const videoData = await get(fetcher, `/web-interface/view${query}`);
      if (videoData?.bvid !== bvid) return null;
      // 标签要不到不耽误存视频
      const tags = await get(fetcher, `/tag/archive/tags${query}`).catch(() => null);
      return { videoData, tags: tags || [] };
    } catch {
      return null;
    }
  }

  const pick = (from, keys) => Object.fromEntries(keys.filter((key) => from?.[key] !== undefined && from[key] !== null).map((key) => [key, from[key]]));
  const SIZE = ["width", "height", "rotate"];

  /** 只留后台用得上的几样（BiliVideo 开头那一张单子） */
  function trimmed(video) {
    const out = pick(video, ["bvid", "title", "desc", "pubdate", "duration", "pic", "redirect_url"]);
    out.owner = pick(video.owner, ["mid", "name", "face"]);
    out.stat = pick(video.stat, ["view", "danmaku", "reply", "like", "coin", "favorite", "share"]);
    out.dimension = pick(video.dimension, SIZE);
    out.pages = (Array.isArray(video.pages) ? video.pages : []).map((page) => {
      const part = pick(page, ["cid", "page", "part", "duration"]);
      if (page?.dimension) part.dimension = pick(page.dimension, SIZE);
      return part;
    });
    if (video.ugc_season) out.ugc_season = pick(video.ugc_season, ["id", "title"]);
    return out;
  }

  /** 地址上正开着这一条自己的视频页（老的 av 号链接照 aid 认）时，在看的是第几集、这一集的编号；在别处存的是 null */
  function watching(data, bvid, url) {
    const video = data?.videoData;
    const open = directOf(url);
    if (!open || video?.bvid !== bvid || !(open.bvid ? open.bvid === bvid : open.aid === Number(video.aid))) return null;
    const part = (Array.isArray(video.pages) ? video.pages : []).find((one) => one?.page === open.page);
    return { page: open.page, cid: Number(part?.cid) || 0 };
  }

  /** 这一条视频的评论在哔哩哔哩归在哪一处（评论.js 照它认） */
  const threadOf = (data) => ({ type: 1, oid: String(data?.videoData?.aid || "") });

  /** 交给保存流程的：拿到的这一条拼成收件请求；拿不到的说清怎么办。play、captions 是在看的那一集的播放地址、字幕（字幕.js），
   *  comments 是已经显示出来的评论，notes 是没带到字幕时提示条接着说的话；from 是不在它自己的视频页上存时，在哪一页（视频动态的那一页）：
   *  手机发来的是那条动态，himind 照它认出存好了 */
  function prepare(data, bvid, action, url, capturedAt, { play = null, captions = null, comments = null, notes = {}, from = "" } = {}) {
    const video = data?.videoData;
    if (!video || video.bvid !== bvid) return { problem: TEXT.missing };
    const tags = (Array.isArray(data.tags) ? data.tags : []).map((tag) => ({ tag_name: String(tag?.tag_name || "") })).filter((tag) => tag.tag_name);
    const here = watching(data, bvid, url);
    const seen = { ...(captions && { captions: { page: here?.page, ...captions } }), ...(comments && { comments }) };
    const raw = { videoData: trimmed(video), tags, ...(here && { page: here.page, ...seen }) };
    const name = String(video.owner?.name || "").trim();
    const note = here ? notes[captions?.state] ?? "" : "";
    return {
      key: bvid,
      memberIds: [bvid],
      payload: protocol.makeCollect({
        source: SOURCE, kind: "video", action, pageUrl: here ? pageUrl(url) : from || watchUrl(bvid), rootId: bvid,
        rootUrl: watchUrl(bvid), raw, capturedAt,
        play: here && play && { page: here.page, ...play },
      }),
      savedText: (name ? `已保存「${name}」的视频` : "已保存这个视频") + note,
      updatedText: `已重新抓取这个视频${note}`,
    };
  }

  globalThis.HimindBiliVideo = Object.freeze({ SOURCE, TEXT, ask, directOf, get, pageUrl, pick, prepare, read, soon, threadOf, watchUrl, watching });
})();
