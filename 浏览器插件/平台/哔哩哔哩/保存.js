(() => {
  "use strict";

  // 哔哩哔哩的保存流程：视频页那一颗（视频保存界面.js）和封面上那些（封面保存界面.js）共用这一份，
  // 存过哪些、正在存哪些只记一处，同一条视频在两处的样子一直一样。
  const video = globalThis.HimindBiliVideo;

  /** 存这一条要的数据。正开着它自己的视频页：等页面上那一份换过来；别处的封面页面上没有它，直接向哔哩哔哩要一次 */
  function read(id) {
    const open = video.directOf(location.href);
    const here = open && (!open.bvid || open.bvid === id);
    return video.read(document, id, here ? {} : { wait: 0 });
  }

  globalThis.HimindBiliSave = globalThis.HimindSaveFlow.create({
    source: video.SOURCE,
    keyOf: (id) => id,
    prepare: async (id, action) => video.prepare(await read(id), id, action, location.href),
    pageUrl: () => video.pageUrl(location.href),
  });
})();
