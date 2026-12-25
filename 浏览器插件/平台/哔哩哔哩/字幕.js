(() => {
  "use strict";

  // 存哔哩哔哩视频时带上正在看的那一集的字幕（哔哩哔哩这条线第 08 张）：单子问页面那一层要（字幕单子.js），照地址把字幕文件要回来——
  // 和用户在网页上打开字幕时网页自己做的是同一个请求，不带登录。
  // 挑一种：ai_type 是 1 的是机器翻成别的语言的，一律不要，外文由 himind 自己翻；lan 不是 ai- 开头的当 UP 主自己传的（推测，没碰到过真的）。
  // UP 主传的和听出来的是同一种语言就用 UP 主的，不然用听出来的那份原文；只有 UP 主传的，先要简体中文。
  // 交给后台的是 { state, uploader, lines }，不交地址。没带到的三种分开：真没有（none）、网页没登录（login）、没读到（unread）。
  const video = globalThis.HimindBiliVideo;
  /** 单子等多久、隔多久看一次；字幕文件最多等多久 */
  const WAIT = 2400;
  const STEP = 300;
  const LIMIT = 8000;
  const TEXT = Object.freeze({
    login: "，登录哔哩哔哩后重新抓取可带上字幕",
    unread: "，未获取到字幕，请稍后重新抓取",
  });

  const spoken = (track) => track.language.replace(/^ai-/, "").split("-")[0].toLowerCase();

  function choose(tracks) {
    const usable = tracks.filter((track) => !track.translated);
    const heard = usable.find((track) => track.language.startsWith("ai-"));
    const uploaded = usable.filter((track) => track !== heard && !track.language.startsWith("ai-"));
    const same = heard ? uploaded.filter((track) => spoken(track) === spoken(heard)) : uploaded;
    const uploader = same.find((track) => /^zh-(cn|hans)/i.test(track.language)) ?? same[0];
    return uploader ? { ...uploader, uploader: true } : heard ? { ...heard, uploader: false } : null;
  }

  const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

  async function listed(doc, cid, wait, step) {
    for (let waited = 0; ; waited += step) {
      const list = video.ask(doc, { captions: cid })?.captions;
      if (list || waited >= wait) return list ?? null;
      await pause(step);
    }
  }

  /** 这一集（cid）的字幕；没带到的写是哪一种，不出错 */
  async function read(doc, cid, { fetcher = globalThis.fetch.bind(globalThis), wait = WAIT, step = STEP } = {}) {
    const list = await listed(doc, cid, wait, step);
    if (!list) return { state: "unread" };
    const track = choose(list.tracks);
    if (!track) return { state: list.login ? "login" : "none" };
    try {
      if (!track.url) return { state: "unread" };
      const response = await fetcher(new URL(track.url, "https://www.bilibili.com").href, { credentials: "omit", signal: AbortSignal.timeout(LIMIT) });
      const { body } = await response.json();
      const lines = body.map((one) => ({ from: Number(one.from), to: Number(one.to), content: String(one.content ?? "") })).filter((one) => one.content.trim());
      return lines.length ? { state: "have", uploader: track.uploader, lines } : { state: "none" };
    } catch {
      return { state: "unread" };
    }
  }

  globalThis.HimindBiliCaptions = Object.freeze({ TEXT, read });
})();
