(() => {
  "use strict";

  // 哔哩哔哩这一集有哪几种字幕（哔哩哔哩这条线第 08 张）：装在页面自己那一层（MAIN）。打开视频、换集时播放器自己会要一份（x/player/wbi/v2），
  // 回来时顺手记下（网页请求.js）。是哪一集照回话里的 cid 认（2026-12-24 在登录着的真页面上核对过）。
  // 没登录时单子是空的、need_login_subtitle 是 true；真没有字幕的也是空的、是 false。
  // 地址带签名、会失效：只留最近几集，点保存时交给插件那一层去要那一份字幕（字幕.js），不交给 himind。
  const requests = globalThis.HimindBiliRequests;
  const lists = requests.recent(); // cid → { login, tracks }

  requests.listen(/^\/x\/player\/(?:wbi\/)?v2$/, (body) => {
    const data = body?.data;
    const cid = Number(data?.cid) || 0;
    if (!cid || !Array.isArray(data.subtitle?.subtitles)) return;
    lists.set(cid, {
      login: data.need_login_subtitle === true,
      tracks: data.subtitle.subtitles.map((one) => ({
        language: String(one?.lan || ""), translated: Number(one?.ai_type) === 1, url: String(one?.subtitle_url || ""),
      })),
    });
  });

  /** 这一集的字幕单子；网页没要过这一集的是 null */
  const of = (cid) => lists.get(cid) ?? null;

  globalThis.HimindBiliCaptionLists = Object.freeze({ of });
})();
