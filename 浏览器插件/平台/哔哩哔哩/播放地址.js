(() => {
  "use strict";

  // 哔哩哔哩这一集的播放地址（哔哩哔哩这条线第 06 张）：装在页面自己那一层（MAIN），document_start 就装上。
  // 打开视频页时写在网页里（window.__playinfo__）；换视频、换集不重新载入页面，是播放器自己去要的（x/player/wbi/playurl），
  // 回来时顺手记下（网页请求.js）。
  // 是哪一集只能照地址的文件名认：开头那串数字就是这一集的编号 cid（2026-12-24 在真页面上核对过）。对不上的不给。
  // 地址约两小时失效，里面带着看的人的账号：只留最近几集，点保存时单独一格交给 himind，不进原始数据。
  const requests = globalThis.HimindBiliRequests;
  const plays = requests.recent(); // cid → 那一份回话的 data

  const first = (value) => (Array.isArray(value) ? value[0] : undefined);
  const address = (one) => one?.baseUrl || one?.base_url || "";

  function cidOf(data) {
    try {
      return Number(new URL(address(first(data?.dash?.video))).pathname.split("/").pop().match(/^(\d+)(?:_\w+)?-/)?.[1]) || 0;
    } catch {
      return 0;
    }
  }

  requests.listen(/^\/x\/player\/(?:wbi\/)?playurl$/, (body) => {
    const cid = cidOf(body?.data);
    if (cid) plays.set(cid, body.data);
  });

  const streams = (list) => (Array.isArray(list) ? list : []).map((one) => ({
    id: Number(one?.id) || 0,
    codecs: String(one?.codecs || ""),
    urls: [address(one), ...(one?.backupUrl || one?.backup_url || [])].filter((url) => typeof url === "string" && url),
  }));

  /** 这一集的画面、声音各档地址；手上没有这一集的是 null */
  function of(cid) {
    const inPage = globalThis.__playinfo__?.data;
    const data = plays.get(cid) || (cidOf(inPage) === cid ? inPage : null);
    if (!data) return null;
    const accept = (Array.isArray(data.accept_quality) ? data.accept_quality : []).map(Number).filter(Number.isSafeInteger);
    return { cid, accept, video: streams(data.dash.video), audio: streams(data.dash.audio) };
  }

  globalThis.HimindBiliPlays = Object.freeze({ of });
})();
