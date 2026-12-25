(() => {
  "use strict";

  // 哔哩哔哩的页面数据（哔哩哔哩这条线第 03 张）：装在页面自己那一层（MAIN），插件那一层问了才读，不改页面、不另外要东西。
  // 这一集的播放地址在 播放地址.js，有哪几种字幕在 字幕单子.js，已经显示出来的评论在 评论.js（同一层，先装上）。
  // 视频那一份是页面自带的 window.__INITIAL_STATE__（videoData、tags）。换视频不重新载入页面，这一份可能还是上一条的：
  // 照实回编号，对不对得上由插件那一层认（视频数据.js）。
  // ready：视频下面那一排是不是已经由网页自己接管了（Vue 挂上了）。没接管就往里插东西，网页接管时对不上、整页会错乱。
  // cards：首页、搜索结果的那些封面（第 04 张）网页接管了没有；side：动态、专栏页右边那一列（第 05 张）接管了没有，道理一样。
  // detail：动态、专栏页自带的那一份（__INITIAL_STATE__.detail）。dynamic：老地址 t.bilibili.com/<编号> 上没有自带的，
  // 读网页画这一条时手里那一份，只回它的编号、种类、视频动态的 BV 号；真要存时整份给（转发的动态要用，第 11 张）。
  // feed：动态列表（动态首页、UP 主空间，第 12 张）里照先后每一条的这三样；要哪一条的整份，问的时候写它的编号（item）。
  // 和插件那一层说话用页面事件，问完当场就答。
  const ASK = "himind-bili-ask";
  const ANSWER = "himind-bili-answer";
  const ROW = ".video-toolbar-left-main";
  const CARD = ".bili-video-card";
  const SIDE = ".side-toolbar";
  const DYNAMIC = ".bili-dyn-item";

  /** 这一块或它上面的哪一层（整页最外层 #app 不算：里面晚接管的部分它管不着）挂上了 Vue */
  function mounted(selector) {
    for (let element = document.querySelector(selector); element && element.id !== "app"; element = element.parentElement) {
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

  /** 页面上画出来的一条条动态，网页手里的那一份；还没画好的那一条是 undefined */
  const drawn = () => [...document.querySelectorAll(DYNAMIC)].map((one) => one.__vue__?.data);
  const brief = (one) => ({ id: String(one?.id_str || ""), type: String(one?.type || ""),
    bvid: String(one?.modules?.module_dynamic?.major?.archive?.bvid || "") });

  /** 编号是 wanted 的那一条，没写就是老地址上正开着的这一条；没画出来、不是这种页面是 null */
  function dynamic(full, wanted) {
    const id = wanted || location.pathname.match(/^\/(\d{5,20})\/?$/)?.[1];
    const shown = id && drawn().find((one) => String(one?.id_str) === id);
    return shown ? { ...brief(shown), ...(full && { item: shown }) } : null;
  }

  document.addEventListener(ASK, (event) => {
    let asked = null;
    try {
      asked = JSON.parse(String(event.detail));
    } catch {
      return;
    }
    const reply = { ask: asked?.ask, ready: false, cards: false, side: false, bvid: "", aid: 0 };
    let text = "";
    try {
      reply.ready = mounted(ROW);
      reply.cards = cards();
      reply.side = mounted(SIDE);
      reply.dynamic = dynamic(asked?.full === true, asked?.item);
      if (asked?.feed) reply.feed = drawn().map(brief);
      const state = globalThis.__INITIAL_STATE__;
      const video = state?.videoData;
      reply.bvid = String(video?.bvid || "");
      reply.aid = Number(video?.aid) || 0;
      // 视频那一份连合集里几十上百集，只在真要存时给
      if (asked?.full === true && video) {
        reply.videoData = video;
        reply.tags = state.tags;
      }
      if (asked?.full === true && state?.detail) reply.detail = state.detail;
      if (asked?.play) reply.play = globalThis.HimindBiliPlays?.of(asked.play) ?? null;
      if (asked?.captions) reply.captions = globalThis.HimindBiliCaptionLists?.of(asked.captions) ?? null;
      if (asked?.comments) reply.comments = globalThis.HimindBiliComments?.of(asked.comments) ?? null;
      text = JSON.stringify(reply);
    } catch {
      // 页面改了结构、读不了：当页面上没有
      text = JSON.stringify({ ask: asked?.ask, ready: reply.ready, cards: reply.cards, side: reply.side, bvid: "", aid: 0 });
    }
    document.dispatchEvent(new CustomEvent(ANSWER, { detail: text }));
  });
})();
