#!/usr/bin/env node
// 检查用的仿哔哩哔哩页面（127.0.0.1:<端口>，端口由 跑检查.sh 挑一个空着的传进来）：视频那一份照 app/Tests/Samples/BiliCollect.json（全是编的）。
//   /video/<BV 号>、/video/av<数>   视频页：视频下面那一排（.video-toolbar-left-main：点赞、投币、收藏、分享四格，每格 92、隔 8，图标 28），
//                                  右边一组（.video-toolbar-right：稿件举报、记笔记，214 宽，挤到时换行）。尺寸照 2026-12-23 在真页面上量的。
//                                  页面自带 window.__INITIAL_STATE__ 和眼前这一集的播放地址 window.__playinfo__；
//                                  加 ?mounted=0 时网页一直不接管那一排，检查叫 biliMount() 才接管。
//   /bangumi/play/ep1              番剧页：长着一样的那一排（不该放按钮）。
//   /、/all                        首页、搜索结果：封面一张张排着（仿哔哩哔哩封面.mjs 画）。
//   /opus/<编号>、/<编号>           专栏、动态页和动态的老地址（仿哔哩哔哩图文.mjs 画）；/feed 是动态列表（仿哔哩哔哩列表.mjs 画）。
//   /x/web-interface/view、/x/tag/archive/tags、/x/polymer/web-dynamic/v1/opus/detail
//                                  哔哩哔哩的读接口（检查用的插件副本往这里要）；/asked 回要过哪几样。
//   /x/player/wbi/playurl          播放地址：换视频、换集以后网页的播放器自己来要，不算进 /asked。
//   /x/player/wbi/v2               字幕单子：打开、换视频、换集时网页的播放器自己来要，也不算；照样例回有字幕（连着一份机器翻的）、没登录、真没有三种。
//   /subtitle/<集的编号>            字幕文件；要过几回看 /subtitles。
//   /x/v2/reply/…                  评论（仿哔哩哔哩评论.mjs）：检查叫 biliScroll() 才滚到评论区、网页自己去要，biliUnfold() 是点开一条的回复。不算进 /asked。
// 换视频不重新载入页面（和真站一样）：biliGo(BV 号, 第几集) 改地址、改标题；页面上那一份过一会儿才换过来（真站上换得比地址慢）。
// biliWidth(像素) 改工具栏多宽（窗口窄时真站是 668）。页面带安全规则只许从本机拿东西，谁向外面要了都记在 __blocked。只供 跑检查.sh 用。
import { readFileSync } from "node:fs";
import { createServer } from "node:http";
import { FEED, FEED_SCRIPT, FEED_STYLE } from "./仿哔哩哔哩列表.mjs";
import { COVER_SCRIPT, COVER_STYLE } from "./仿哔哩哔哩封面.mjs";
import { commentReply, COMMENT_SCRIPT } from "./仿哔哩哔哩评论.mjs";
import { OPUS_SCRIPT, OPUS_STYLE, OPUS_VIDEO, opusReply } from "./仿哔哩哔哩图文.mjs";

const PORT = Number(process.argv[2]);
const POLICY = "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self'";
const samples = JSON.parse(readFileSync(new URL("../../app/Tests/Samples/BiliCollect.json", import.meta.url), "utf8"));
/** 换到这一条时，播放器过 0.9 秒才拿到播放地址 */
const LATE = "BV1Auto00002";
/** BV 号 → 页面上那一份（比插件要的多几样，真页面就是这样）。封面那一段另用三个编号（BV1Cover0001 起），图文那一段的视频动态也另用一个，
 *  自动保存那一步另用两个（BV1Auto00001 起），内容一样：几段接着跑时，前面存过的不会让后面一打开就是蓝勾 */
const VIDEOS = Object.fromEntries(["single", "parts", "season"].flatMap((name, index) => {
  const { videoData, tags } = samples[name].raw;
  const one = (bvid, aid) => [bvid, { videoData: { ...videoData, bvid, aid, tid: 17 }, tags }];
  return [one(videoData.bvid, 100000001 + index), one(`BV1Cover000${index + 1}`, 100000011 + index),
    ...(index === 0 ? [one(OPUS_VIDEO, 100000021), one("BV1Auto00001", 100000031), one(LATE, 100000032),
      one(FEED.bvid, 100000041)] : [])];
}));

/** 哪一集的播放地址（编的，指不到真东西） */
const playInfo = (cid) => {
  const at = (id) => `https://upos-sz-fake.bilivideo.com/upgcxcode/${cid}/${cid}_nb2-1-${id}.m4s?mid=7`;
  return { code: 0, data: { accept_quality: [80, 64], dash: { duration: 1,
    video: [{ id: 80, baseUrl: at(30080), backupUrl: [], codecs: "avc1.640028", width: 1920 }],
    audio: [{ id: 30280, baseUrl: at(30280), backupUrl: null, codecs: "mp4a.40.2" }] } } };
};

/** 哪一集有哪几种字幕：样例里那一集存下的是什么，单子就是什么样 */
const CAPTIONS = Object.fromEntries(["single", "parts", "season"].map((name) => {
  const { videoData, page, captions } = samples[name].raw;
  return [videoData.pages.find((part) => part.page === page).cid, captions];
}));
const captionList = (cid) => {
  const { state } = CAPTIONS[cid] ?? {};
  const track = (lan, aiType, url) => ({ lan, lan_doc: lan, type: 1, ai_type: aiType, ai_status: 2, subtitle_url: url });
  const at = (name) => `http://127.0.0.1:${PORT}/subtitle/${name}`;
  const subtitles = state === "have" ? [track("ai-en", 1, at("translated")), track("ai-zh", 0, at(cid))] : [];
  return { code: 0, data: { cid, need_login_subtitle: state === "login", subtitle: { allow_submit: false, subtitles } } };
};
const captionFile = (cid) => ({ version: "v1", type: "AIsubtitle", lang: "zh",
  body: (CAPTIONS[cid]?.lines ?? []).map((line, index) => ({ ...line, sid: index + 1, location: 2, music: 0 })) });

const STYLE = `
:root { --text2: #61666D; --brand_blue: #00AEEC; }
html { background: #fff; color: #222; font: 12px/28px -apple-system, "PingFang SC", sans-serif; }
body { margin: 0; padding: 40px 41px; }
h1 { font-size: 20px; margin: 0 0 16px; }
.video-toolbar-container { display: flex; justify-content: space-between; width: 978px; min-height: 57px; border-bottom: 1px solid #e3e5e7; }
.video-toolbar-left, .video-toolbar-left-main { display: flex; align-items: center; height: 28px; position: relative; }
.toolbar-left-item-wrap { width: 92px; margin-right: 8px; position: relative; }
.video-toolbar-left-item { display: flex; align-items: center; height: 28px; color: var(--text2); white-space: nowrap;
  font: 500 13px/28px -apple-system, "PingFang SC", sans-serif; cursor: pointer; }
.video-toolbar-left-item svg { width: 28px; height: 28px; margin-right: 8px; flex: none; }
.video-toolbar-right { display: flex; flex: 0 1 214px; height: 28px; color: var(--text2); font-size: 13px; }
.video-toolbar-right > * { margin-right: 20px; }
${COVER_STYLE}
${FEED_STYLE}
${OPUS_STYLE}`;

// 页面自己的脚本：画那一排、接管、换视频
const PAGE_SCRIPT = `(() => {
  const VIDEOS = ${JSON.stringify(VIDEOS)};
  const icon = '<svg viewBox="0 0 28 28"><circle cx="14" cy="14" r="11.5" fill="currentColor"/></svg>';
  const item = (cls, words) => '<div class="toolbar-left-item-wrap"><div class="' + cls + ' video-toolbar-left-item">' + icon
    + '<span class="video-toolbar-item-text">' + words + '</span></div></div>';
  const bar = () => '<div id="arc_toolbar_report"><div class="video-toolbar-container"><div class="video-toolbar-left">'
    + '<div class="video-toolbar-left-main">' + item('video-like', '3.1万') + item('video-coin', '983') + item('video-fav', '5433')
    + item('video-share-wrap', '803') + '</div></div><div class="video-toolbar-right"><div>稿件举报</div><div>记笔记</div></div></div></div>';
  const stateFor = (bvid) => structuredClone(VIDEOS[bvid]);
  const cidOf = (bvid, p) => VIDEOS[bvid].videoData.pages[p - 1].cid;
  window.biliMount = () => {
    for (const id of ['app', 'arc_toolbar_report']) document.getElementById(id).__vue__ = {};
    window.biliReady = true;
    // 真站接管以后页面还在不停地变（弹幕、推荐）
    document.getElementById('app').append(document.createElement('i'));
    return true;
  };
  window.biliGo = (bvid, p = 1) => {
    history.pushState({}, '', '/video/' + bvid + (p > 1 ? '?p=' + p : ''));
    document.querySelector('h1').textContent = VIDEOS[bvid].videoData.title;
    fetch('/x/player/wbi/playurl?bvid=' + bvid + '&cid=' + cidOf(bvid, p));
    fetch('/x/player/wbi/v2?bvid=' + bvid + '&cid=' + cidOf(bvid, p));
    setTimeout(() => { window.__INITIAL_STATE__ = stateFor(bvid); }, 600);
    return true;
  };
  window.biliWidth = (width) => { document.querySelector('.video-toolbar-container').style.width = width + 'px'; return true; };
  // 眼前这一条的评论照它的 aid 要
  const thread = () => ({ type: 1, oid: VIDEOS[location.pathname.split('/')[2]].videoData.aid });
  (${COMMENT_SCRIPT})(thread);
  const path = location.pathname;
  const id = path.split('/')[2] || '';
  const bvid = id.startsWith('BV') ? id : Object.keys(VIDEOS).find((one) => 'av' + VIDEOS[one].videoData.aid === id);
  const shown = bvid || Object.keys(VIDEOS)[0];
  window.__INITIAL_STATE__ = stateFor(shown);
  const opened = cidOf(shown, Number(new URLSearchParams(location.search).get('p')) || 1);
  window.__playinfo__ = (${playInfo.toString()})(opened);
  fetch('/x/player/wbi/v2?bvid=' + shown + '&cid=' + opened);
  document.body.innerHTML = '<div id="app"><h1></h1>' + bar() + '</div>';
  document.querySelector('h1').textContent = VIDEOS[shown].videoData.title;
  window.biliReady = false;
  if (!new URLSearchParams(location.search).has('mounted')) window.biliMount();
})();`;

/** 向读接口要过的，照先后 */
const asked = [];
const subtitles = [];

function page(script = "/page.js") {
  return `<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="${POLICY}">
<title>仿哔哩哔哩</title><style>${STYLE}</style>
<script>window.__blocked = []; document.addEventListener('securitypolicyviolation', (event) => window.__blocked.push(event.blockedURI));</script>
</head><body><script src="${script}"></script></body></html>`;
}

createServer((request, response) => {
  const url = new URL(request.url, "http://127.0.0.1");
  const send = (type, body) => {
    response.writeHead(200, { "content-type": `${type}; charset=utf-8` });
    response.end(body);
  };
  if (url.pathname === "/page.js") return send("text/javascript", PAGE_SCRIPT);
  if (url.pathname === "/covers.js") return send("text/javascript", COVER_SCRIPT);
  if (url.pathname === "/opus.js") return send("text/javascript", OPUS_SCRIPT);
  if (url.pathname === "/feed.js") return send("text/javascript", FEED_SCRIPT);
  if (url.pathname === "/asked") return send("application/json", JSON.stringify(asked));
  if (url.pathname === "/x/player/wbi/playurl") {
    const answer = () => send("application/json", JSON.stringify(playInfo(Number(url.searchParams.get("cid")))));
    return url.searchParams.get("bvid") === LATE ? setTimeout(answer, 900) : answer();
  }
  if (url.pathname === "/x/player/wbi/v2") return send("application/json", JSON.stringify(captionList(Number(url.searchParams.get("cid")))));
  if (url.pathname === "/subtitles") return send("application/json", JSON.stringify(subtitles));
  if (url.pathname.startsWith("/subtitle/")) {
    subtitles.push(url.pathname);
    return send("application/json", JSON.stringify(captionFile(url.pathname.split("/").pop())));
  }
  if (url.pathname.startsWith("/x/v2/reply/")) return send("application/json", JSON.stringify(commentReply(url)));
  if (url.pathname.startsWith("/x/")) {
    asked.push(url.pathname + url.search);
    if (url.pathname.endsWith("/opus/detail")) return send("application/json", JSON.stringify(opusReply(url.searchParams.get("id"))));
    const found = VIDEOS[url.searchParams.get("bvid")];
    const data = url.pathname === "/x/tag/archive/tags" ? found?.tags : found?.videoData;
    return send("application/json", JSON.stringify(found ? { code: 0, data } : { code: -404, data: null }));
  }
  if (url.pathname === "/" || url.pathname === "/all") return send("text/html", page("/covers.js"));
  if (/^\/(opus\/)?\d+$/.test(url.pathname)) return send("text/html", page("/opus.js"));
  if (url.pathname === "/feed") return send("text/html", page("/feed.js"));
  if (url.pathname === "/bangumi/play/ep1" || /^\/video\/(BV[A-Za-z0-9]{10}|av\d+)\/?$/.test(url.pathname)) {
    return send("text/html", page());
  }
  response.writeHead(404, { "content-type": "text/plain; charset=utf-8" });
  response.end("没有这一页");
}).listen(PORT, "127.0.0.1");
