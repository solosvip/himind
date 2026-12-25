(() => {
  "use strict";

  // 哔哩哔哩的保存流程：视频页那一颗（视频保存界面.js）、封面上那些（封面保存界面.js）、动态和专栏页那一颗（图文保存界面.js）、
  // 动态列表里每一条那一颗（列表保存界面.js）共用这一份，
  // 存过哪些、正在存哪些只记一处，同一条在几处的样子一直一样。编号全是数字的是图文，BV 开头的是视频。
  const video = globalThis.HimindBiliVideo;
  const captions = globalThis.HimindBiliCaptions;
  const opus = globalThis.HimindBiliOpus;

  /** 存这一条视频要的数据。正开着它自己的视频页：等页面上那一份换过来；别处的封面页面上没有它，直接向哔哩哔哩要一次 */
  function read(id) {
    const open = video.directOf(location.href);
    const here = open && (!open.bvid || open.bvid === id);
    return video.read(document, id, here ? {} : { wait: 0 });
  }

  async function prepare(id, action) {
    if (/^\d+$/.test(id)) {
      const item = await opus.read(document, id);
      const comments = video.ask(document, { comments: opus.threadOf(item) })?.comments;
      return opus.prepare(item, id, action, location.href, "", { comments });
    }
    // 拿数据、要字幕时用户可能换到下一条了：是哪一条、第几集照点的那一下认
    const url = location.href;
    const data = await read(id);
    const cid = video.watching(data, id, url)?.cid;
    if (!cid) return video.prepare(data, id, action, url, "", { from: opus.pageUrl(url) });
    // 换了视频，播放地址、字幕单子都是播放器过一会儿才去要的（自动保存来得比手点快）：一起等一等，没等到的照没有存
    const playing = video.soon(() => video.ask(document, { play: cid })?.play, { wait: 1500 });
    const [words, play] = await Promise.all([captions.read(document, cid), playing]);
    const comments = video.ask(document, { comments: video.threadOf(data) })?.comments;
    return video.prepare(data, id, action, url, "", { play, comments, captions: words, notes: captions.TEXT });
  }

  globalThis.HimindBiliSave = globalThis.HimindSaveFlow.create({
    source: video.SOURCE,
    keyOf: (id) => id,
    prepare,
    pageUrl: () => video.pageUrl(location.href) || opus.pageUrl(location.href),
  });
})();
