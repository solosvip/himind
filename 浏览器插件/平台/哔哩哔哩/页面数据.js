(() => {
  "use strict";

  // 哔哩哔哩的页面数据（哔哩哔哩这条线第 03 张）：装在页面自己那一层（MAIN），插件那一层问了才读，不改页面、不另外要东西。
  // 视频那一份是页面自带的 window.__INITIAL_STATE__（videoData、tags）。换视频不重新载入页面，这一份可能还是上一条的：
  // 照实回编号，对不对得上由插件那一层认（视频数据.js）。
  // ready：视频下面那一排是不是已经由网页自己接管了（Vue 挂上了）。没接管就往里插东西，网页接管时对不上、整页会错乱。
  // cards：首页、搜索结果的那些封面（第 04 张）网页接管了没有，道理一样。
  // 和插件那一层说话用页面事件，问完当场就答。
  const ASK = "himind-bili-ask";
  const ANSWER = "himind-bili-answer";
  const ROW = ".video-toolbar-left-main";
  const CARD = ".bili-video-card";

  /** 那一排或它上面的哪一层（整页最外层 #app 不算：里面晚接管的部分它管不着）挂上了 Vue */
  function ready() {
    for (let element = document.querySelector(ROW); element && element.id !== "app"; element = element.parentElement) {
      if (element.__vue__ || element.__vueParentComponent) return true;
    }
    return false;
  }

  /** 首页、搜索页最外层挂上 Vue 的那一刻，所有封面一起接管完（2026-12-24 在两种真页面上量的：同一毫秒） */
  function cards() {
    for (let element = document.querySelector(CARD); element; element = element.parentElement) {
      if (element.__vue_app__) return true;
    }
    return false;
  }

  document.addEventListener(ASK, (event) => {
    let asked = null;
    try {
      asked = JSON.parse(String(event.detail));
    } catch {
      return;
    }
    const reply = { ask: asked?.ask, ready: false, cards: false, bvid: "", aid: 0 };
    let text = "";
    try {
      reply.ready = ready();
      reply.cards = cards();
      const state = globalThis.__INITIAL_STATE__;
      const video = state?.videoData;
      reply.bvid = String(video?.bvid || "");
      reply.aid = Number(video?.aid) || 0;
      // 视频那一份连合集里几十上百集，只在真要存时给
      if (asked?.full === true && video) {
        reply.videoData = video;
        reply.tags = state.tags;
      }
      text = JSON.stringify(reply);
    } catch {
      // 页面改了结构、读不了：当页面上没有
      text = JSON.stringify({ ask: asked?.ask, ready: reply.ready, cards: reply.cards, bvid: "", aid: 0 });
    }
    document.dispatchEvent(new CustomEvent(ANSWER, { detail: text }));
  });
})();
