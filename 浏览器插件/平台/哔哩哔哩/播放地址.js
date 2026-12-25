(() => {
  "use strict";

  // 哔哩哔哩这一集的播放地址（哔哩哔哩这条线第 06 张）：装在页面自己那一层（MAIN），document_start 就装上。
  // 打开视频页时写在网页里（window.__playinfo__）；换视频、换集不重新载入页面，是播放器自己去要的（x/player/wbi/playurl），
  // 这里在回来时顺手记下。只读不改、不另外去要，任何一步出错都吞掉，绝不影响哔哩哔哩本身。
  // 是哪一集只能照地址的文件名认：开头那串数字就是这一集的编号 cid（2026-12-24 在真页面上核对过）。对不上的不给。
  // 地址约两小时失效，里面带着看的人的账号：只留最近几集，点保存时单独一格交给 himind，不进原始数据。
  const PLAY = /^\/x\/player\/(?:wbi\/)?playurl$/;
  const KEEP = 8;
  const plays = new Map(); // cid → 那一份回话的 data

  const first = (value) => (Array.isArray(value) ? value[0] : undefined);
  const address = (one) => one?.baseUrl || one?.base_url || "";

  function cidOf(data) {
    try {
      return Number(new URL(address(first(data?.dash?.video))).pathname.split("/").pop().match(/^(\d+)(?:_\w+)?-/)?.[1]) || 0;
    } catch {
      return 0;
    }
  }

  function remember(body) {
    const data = body?.data;
    const cid = cidOf(data);
    if (!cid) return;
    plays.delete(cid);
    plays.set(cid, data);
    if (plays.size > KEEP) plays.delete(plays.keys().next().value);
  }

  const wanted = (url) => PLAY.test(new URL(String(url || ""), location.href).pathname);

  const originalFetch = globalThis.fetch;
  if (typeof originalFetch === "function") {
    globalThis.fetch = function himindFetch(...args) {
      const answer = originalFetch.apply(this, args);
      try {
        if (wanted(args[0]?.url ?? args[0])) answer.then((response) => response.clone().json()).then(remember).catch(() => {});
      } catch {
        // 认不出是要什么的：不看
      }
      return answer;
    };
  }

  const originalOpen = globalThis.XMLHttpRequest?.prototype.open;
  if (originalOpen) {
    XMLHttpRequest.prototype.open = function himindOpen(method, url, ...rest) {
      try {
        if (wanted(url)) {
          this.addEventListener("load", () => {
            try {
              remember(this.responseType === "json" ? this.response : JSON.parse(this.responseText));
            } catch {
              // 不是 JSON、读不了：这一份不记，哔哩哔哩照常
            }
          }, { once: true });
        }
      } catch {
        // 同上
      }
      return originalOpen.call(this, method, url, ...rest);
    };
  }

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
