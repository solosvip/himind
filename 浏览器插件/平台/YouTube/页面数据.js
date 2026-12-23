(() => {
  "use strict";

  // YouTube 视频的页面数据（YouTube这条线第 04 张）：装在页面自己那一层（MAIN），document_start 就装上。
  // 视频本身问播放器要（movie_player 的 getPlayerResponse，和 YouTube 自己画页面用的同一份；Shorts 是 #shorts-player），
  // 简介下面那些（章节、点赞数、频道头像）在 ytInitialData 和换视频时 YouTube 自己要的 /youtubei/v1/next 回复里（2026-12-17 调研核对的）。
  // 评论不存（2026-12-17 用户在问答台 4d61 定的），往下翻时那几份 next 回复里的评论不看。
  // 这里在请求回来时顺手看一眼记下，只读不改、不另外去要，任何一步出错都吞掉，绝不影响 YouTube 本身。
  // 字幕：直接去要拿到空的（YouTube 加了口令），只能让播放器自己去要——点保存时打开一下字幕（人工的、原声语言的优先），
  // 等播放器要回来的那份（/api/timedtext，json3），马上关回原来的样子、把 YouTube 记的字幕偏好还原。之前播放器要过的直接用，不再打开。
  // 和插件那一层说话用页面事件：问的带一个编号，答的时候带回去（字幕要等播放器，答得晚，所以不像抖音那样同步答）。
  const ASK = "himind-youtube-ask";
  const ANSWER = "himind-youtube-answer";
  const ID = /^[A-Za-z0-9_-]{11}$/;
  /** 等播放器要回字幕最多等多久 */
  const CAPTIONS_WAIT = 8000;
  /** 字幕偏好：YouTube 记在这几个键里，打开一下字幕会改掉它们，关回去时照原样放回 */
  const PREFS = /^yt-player-caption/;
  /** 关回去以后隔多久再还原一次偏好 */
  const PREFS_SETTLE = 2000;

  const nexts = new Map(); // 视频编号 → 简介下面那些 { chapters, avatar, likes }
  const captions = new Map(); // `${视频编号}|${语言}|${kind}` → json3
  const waiting = []; // 等字幕的 { key, resolve }

  /** 照路径在一大份 JSON 里找第一个叫这个名字的东西（YouTube 的结构层层套，位置常变，按名字找最稳）；找不到是 undefined */
  function find(value, key, depth = 0) {
    if (!value || typeof value !== "object" || depth > 40) return undefined;
    if (Object.prototype.hasOwnProperty.call(value, key)) return value[key];
    for (const child of Array.isArray(value) ? value : Object.values(value)) {
      const found = find(child, key, depth + 1);
      if (found !== undefined) return found;
    }
    return undefined;
  }

  /** 章节：YouTube 从简介里拆出来的（macroMarkersListItemRenderer，自动章节也在这里）；[{ start 秒, title }] */
  function chaptersOf(next) {
    const out = [];
    const seen = new Set();
    const walk = (value, depth = 0) => {
      if (!value || typeof value !== "object" || depth > 40) return;
      const item = value.macroMarkersListItemRenderer;
      if (item) {
        const title = item.title?.simpleText ?? item.title?.runs?.map((run) => run.text).join("") ?? "";
        const start = item.onTap?.watchEndpoint?.startTimeSeconds;
        if (typeof start === "number" && title && !seen.has(start)) {
          seen.add(start);
          out.push({ start, title });
        }
        return;
      }
      for (const child of Array.isArray(value) ? value : Object.values(value)) walk(child, depth + 1);
    };
    walk(next?.engagementPanels);
    return out.sort((a, b) => a.start - b.start);
  }

  /** 点赞数：点赞按钮的说明「与另外 309,148 人一起顶此视频」里的数（这里给的是准数，按钮上写的是「30万」） */
  function likesOf(next) {
    const like = find(find(next, "segmentedLikeDislikeButtonViewModel"), "likeButtonViewModel");
    const text = find(like, "accessibilityText");
    const digits = typeof text === "string" ? text.match(/\d[\d,.\s]*/)?.[0].replace(/[,.\s]/g, "") : "";
    return digits ? Number(digits) : null;
  }

  /** 视频页的 next 回复（第一次打开是 ytInitialData，换视频是 /youtubei/v1/next）：记下章节、点赞数、频道头像 */
  function readNext(next) {
    const id = next?.currentVideoEndpoint?.watchEndpoint?.videoId;
    if (typeof id === "string" && ID.test(id)) {
      const owner = find(next, "videoOwnerRenderer");
      const avatar = owner?.thumbnail?.thumbnails?.at?.(-1)?.url;
      nexts.set(id, { chapters: chaptersOf(next), likes: likesOf(next), avatar: typeof avatar === "string" ? avatar : "" });
    }
  }

  /** 播放器要回来的字幕：记下，等着的叫醒 */
  function readCaptions(url, json) {
    if (!Array.isArray(json?.events)) return;
    const params = new URL(url, location.href).searchParams;
    // 播放器把字幕翻成别的语言显示的那份（tlang）不是原文，不记
    if (params.get("tlang")) return;
    const key = `${params.get("v")}|${params.get("lang")}|${params.get("kind") === "asr" ? "asr" : ""}`;
    captions.set(key, json);
    for (let index = waiting.length - 1; index >= 0; index -= 1) {
      if (waiting[index].key === key) waiting.splice(index, 1)[0].resolve(json);
    }
  }

  /** 一个请求回来了：是 YouTube 自己要的那几种就看一眼 */
  function seen(url, text) {
    const path = String(url || "");
    if (!/\/youtubei\/v1\/next|\/api\/timedtext/.test(path)) return;
    const json = typeof text === "string" ? JSON.parse(text) : text;
    if (path.includes("/api/timedtext")) readCaptions(path, json);
    else readNext(json);
  }

  const originalFetch = globalThis.fetch;
  if (typeof originalFetch === "function") {
    globalThis.fetch = function (input, init) {
      const promise = originalFetch.apply(this, arguments);
      try {
        const url = typeof input === "string" ? input : input?.url;
        if (/\/youtubei\/v1\/next|\/api\/timedtext/.test(String(url || ""))) {
          promise.then((response) => response.clone().text()).then((text) => seen(url, text)).catch(() => {});
        }
      } catch {
        // 看不了这一回：YouTube 照常
      }
      return promise;
    };
  }

  const originalOpen = globalThis.XMLHttpRequest?.prototype?.open;
  if (originalOpen) {
    globalThis.XMLHttpRequest.prototype.open = function (method, url, ...rest) {
      try {
        if (/\/youtubei\/v1\/next|\/api\/timedtext/.test(String(url || ""))) {
          this.__himindUrl = String(url);
          this.addEventListener("load", () => {
            try {
              const type = this.responseType;
              seen(this.__himindUrl, type === "json" ? this.response : this.responseText);
            } catch {
              // 不是 JSON 或格式变了：这次不收，YouTube 照常
            }
          });
        }
      } catch {
        // 同上
      }
      return originalOpen.call(this, method, url, ...rest);
    };
  }

  /** 正在放的播放器：视频页是 #movie_player，Shorts 是 #shorts-player（换一条 Shorts 换的是同一个播放器里的视频） */
  function playerFor(id) {
    for (const player of [document.querySelector("#shorts-player"), document.querySelector("#movie_player")]) {
      try {
        if (player?.getPlayerResponse?.()?.videoDetails?.videoId === id) return player;
      } catch {
        // 这个播放器还没准备好
      }
    }
    return null;
  }

  /** 视频本身那一份：先问播放器，播放器还没换过来的看页面第一次打开带的那份 */
  function playerResponse(id, player) {
    try {
      const response = player?.getPlayerResponse?.();
      if (response?.videoDetails?.videoId === id) return response;
    } catch {
      // 用下面那份
    }
    const first = globalThis.ytInitialPlayerResponse;
    return first?.videoDetails?.videoId === id ? first : null;
  }

  /** 挑一条字幕：原声语言的人工字幕优先，其次自动字幕（照原声生成的，说的就是视频里的话），都没有才用别的语言的人工字幕（多半是翻译）。
   * 原声是什么语言：自动字幕那一条的语言最准（2026-12-17 TED 那个视频的数据里没写 defaultAudioLanguage，人工字幕有几十种，按先后挑挑到了阿尔巴尼亚语），
   * 没有自动字幕看 YouTube 给原声配的默认字幕（audioTracks 的 defaultCaptionTrackIndex），再看 defaultAudioLanguage */
  function pickTrack(response) {
    const tracks = response?.captions?.playerCaptionsTracklistRenderer?.captionTracks;
    if (!Array.isArray(tracks) || !tracks.length) return null;
    const audio = lang(audioOf(response));
    const manual = tracks.filter((track) => track.kind !== "asr");
    return manual.find((track) => audio && lang(track.languageCode) === audio) || tracks.find((track) => track.kind === "asr") || manual[0] || null;
  }

  const lang = (code) => String(code || "").split("-")[0];

  /** 原声是什么语言（挑字幕那里说了为什么这样认）；认不出是空的 */
  function audioOf(response) {
    const list = response?.captions?.playerCaptionsTracklistRenderer;
    const tracks = Array.isArray(list?.captionTracks) ? list.captionTracks : [];
    const index = list?.audioTracks?.[list?.defaultAudioTrackIndex ?? 0]?.defaultCaptionTrackIndex;
    return String(tracks.find((track) => track.kind === "asr")?.languageCode || tracks[index]?.languageCode
      || response?.microformat?.playerMicroformatRenderer?.defaultAudioLanguage || "");
  }

  /** 画面的宽高：照最清楚的那一档视频流（microformat 里写的 480×360 是嵌入框的默认大小，不是视频的样子；Shorts 是竖的） */
  function sizeOf(response) {
    const formats = [...(response?.streamingData?.adaptiveFormats || []), ...(response?.streamingData?.formats || [])]
      .filter((format) => format?.width > 0 && format?.height > 0);
    const best = formats.sort((a, b) => b.width * b.height - a.width * a.height)[0];
    return best ? { width: best.width, height: best.height } : null;
  }

  /** YouTube 记的字幕偏好（localStorage 里那几个键）照原样拍下来，关回去时放回 */
  function snapshotPrefs() {
    const saved = new Map();
    try {
      for (let index = 0; index < localStorage.length; index += 1) {
        const key = localStorage.key(index);
        if (PREFS.test(key)) saved.set(key, localStorage.getItem(key));
      }
    } catch {
      // 读不了就不还原
    }
    return saved;
  }

  function restorePrefs(saved) {
    try {
      for (let index = localStorage.length - 1; index >= 0; index -= 1) {
        const key = localStorage.key(index);
        if (PREFS.test(key) && !saved.has(key)) localStorage.removeItem(key);
      }
      for (const [key, value] of saved) localStorage.setItem(key, value);
    } catch {
      // 同上
    }
  }

  /** 这个视频的字幕：要过的直接给；没要过的让播放器打开一下去要，要到（或等太久）就关回原样。没有字幕、要不到是 null */
  async function captionsFor(id, response, player) {
    const track = pickTrack(response);
    if (!track) return null;
    const key = `${id}|${track.languageCode}|${track.kind === "asr" ? "asr" : ""}`;
    const describe = (json) => json && {
      language: track.languageCode, kind: track.kind === "asr" ? "auto" : "manual",
      name: track.name?.simpleText ?? track.name?.runs?.map((run) => run.text).join("") ?? "", events: json.events,
    };
    if (captions.has(key)) return describe(captions.get(key));
    if (!player?.setOption) return null;
    const prefs = snapshotPrefs();
    let before = null;
    try {
      before = player.getOption?.("captions", "track") || null;
    } catch {
      before = null;
    }
    const arrived = new Promise((resolve) => {
      const waiter = { key, resolve: (json) => {
        clearTimeout(timer);
        resolve(json);
      } };
      const timer = setTimeout(() => {
        const index = waiting.indexOf(waiter);
        if (index >= 0) waiting.splice(index, 1);
        resolve(null);
      }, CAPTIONS_WAIT);
      waiting.push(waiter);
    });
    try {
      player.loadModule?.("captions");
      // 带上字幕编号（vss_id：人工的 .en、自动的 a.en）：只说语言的话播放器分不清「英语」和「英语（自动生成）」
      player.setOption("captions", "track", { languageCode: track.languageCode, kind: track.kind === "asr" ? "asr" : "", vss_id: track.vssId });
    } catch {
      // 播放器不让开：等到时候当没要到
    }
    const json = await arrived;
    try {
      player.setOption("captions", "track", before?.languageCode ? before : {});
    } catch {
      // 关不回去也照常往下（偏好下面还原）
    }
    // 播放器关回去以后还会再写一回偏好（换回原来那条字幕时），过一会儿再还原一次
    restorePrefs(prefs);
    setTimeout(() => restorePrefs(prefs), PREFS_SETTLE);
    return describe(json);
  }

  /** 插件那一层问的这一条：视频那一份要紧的几块、简介下面那些、记下的评论、字幕（问了才要）；页面还没有这一条的是 null */
  async function answer(id, wantCaptions) {
    const player = playerFor(id);
    const response = playerResponse(id, player);
    if (!response) return null;
    const first = globalThis.ytInitialData;
    if (first?.currentVideoEndpoint?.watchEndpoint?.videoId === id && !nexts.has(id)) readNext(first);
    const tracks = response.captions?.playerCaptionsTracklistRenderer?.captionTracks;
    return {
      videoDetails: response.videoDetails,
      microformat: response.microformat?.playerMicroformatRenderer || null,
      playability: { status: response.playabilityStatus?.status || "", reason: response.playabilityStatus?.reason || "",
        embeddable: response.playabilityStatus?.playableInEmbed !== false },
      hasCaptions: Array.isArray(tracks) && tracks.length > 0,
      language: audioOf(response),
      size: sizeOf(response),
      next: nexts.get(id) || null,
      captions: wantCaptions ? await captionsFor(id, response, player) : null,
    };
  }

  document.addEventListener(ASK, (event) => {
    let ask = null;
    try {
      ask = JSON.parse(String(event.detail));
    } catch {
      return;
    }
    const reply = (data) => document.dispatchEvent(new CustomEvent(ANSWER, { detail: JSON.stringify({ ask: ask.ask, data }) }));
    if (!ask || typeof ask.video !== "string" || !ID.test(ask.video)) return reply(null);
    answer(ask.video, ask.captions === true).then(reply, () => reply(null));
  });
})();
