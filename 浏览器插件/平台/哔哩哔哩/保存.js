(() => {
  "use strict";

  // 哔哩哔哩的保存流程：视频页那一颗（视频保存界面.js）、封面上那些（封面保存界面.js）、动态和专栏页那一颗（图文保存界面.js）共用这一份，
  // 存过哪些、正在存哪些只记一处，同一条在几处的样子一直一样。编号全是数字的是图文，BV 开头的是视频。
  const video = globalThis.HimindBiliVideo;
  const opus = globalThis.HimindBiliOpus;

  /** 存这一条视频要的数据。正开着它自己的视频页：等页面上那一份换过来；别处的封面页面上没有它，直接向哔哩哔哩要一次 */
  function read(id) {
    const open = video.directOf(location.href);
    const here = open && (!open.bvid || open.bvid === id);
    return video.read(document, id, here ? {} : { wait: 0 });
  }

  async function prepare(id, action) {
    if (/^\d+$/.test(id)) return opus.prepare(await opus.read(document, id), id, action, location.href);
    return video.prepare(await read(id), id, action, location.href, "", (cid) => video.ask(document, { play: cid })?.play ?? null);
  }

  globalThis.HimindBiliSave = globalThis.HimindSaveFlow.create({
    source: video.SOURCE,
    keyOf: (id) => id,
    prepare,
    pageUrl: () => video.pageUrl(location.href) || opus.pageUrl(location.href),
  });
})();
