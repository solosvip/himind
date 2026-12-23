#!/usr/bin/env node
// 检查用的仿 YouTube 页面（127.0.0.1:<端口>，端口由 跑检查.sh 挑一个空着的传进来）：视频、字幕照 仿YouTube数据.mjs（结构照真页面，内容是编的）。
//   /watch?v=<编号>     视频页：标题下面右边那一排（ytd-watch-metadata #top-level-buttons-computed：赞踩一颗、分享一颗，40 的灰圆钮、隔 8），
//                       后面是 YouTube 自己的几颗（下载、保存到播放列表）和「其他操作」；播放器 #movie_player 是个假的：
//                       getPlayerResponse 交这一条，setOption 换字幕时像真播放器一样自己去要 /api/timedtext（json3）。
//   /shorts/<编号>      Shorts：右边一列（reel-action-bar-view-model）每项一个 48 的灰圆钮、下面一行字；播放器是 #shorts-player。
//                       往下刷照 fakeVid0001 → 0002 → 0003 → 0004 的先后；0003、0004 是自动保存（第 06 张）用的，前面几段没存过它们。
//   /                   首页：一排视频卡片（不该放按钮）。
// 换视频不重新载入页面（和真 YouTube 一样）：视频页 ytGo(编号) 改地址、重画那一排、发 yt-navigate-finish；Shorts 按向下键换到下一条，
// 改地址、重画那一列。ytTheme(true) 换深色（<html dark>）。这些记号、尺寸照 2026-12-17 在真页面上看的（项目测试文件/YouTube调研/按钮放哪的层级.json）。
// 页面带安全规则只许从本机拿东西：视频里 YouTube 的图片地址一个也不真去连，谁去要了都记在 __blocked（检查核对插件没向 YouTube 多要东西）。
// 保存按钮由装好的插件自己放上去，检查真点。只供 跑检查.sh 用。
import { createServer } from "node:http";
import * as fake from "./仿YouTube数据.mjs";

const PORT = Number(process.argv[2]);
const POLICY = "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self'";
const ORDER = [fake.videoId, fake.otherId, ...fake.autoIds];
const RESPONSES = Object.fromEntries(ORDER.map((id) => [id, fake.player(id)]));
const STYLE = `
html { background: #fff; color: #0f0f0f; font: 14px Roboto, Arial, sans-serif; }
html[dark] { background: #0f0f0f; color: #f1f1f1; }
body { margin: 0; padding: 24px; }
.player { width: 640px; height: 360px; background: #000; }
#top-row { display: flex; justify-content: space-between; align-items: center; margin-top: 12px; width: 1000px; }
#actions, #actions-inner, #menu { display: flex; }
ytd-menu-renderer { display: flex; align-items: center; }
#top-level-buttons-computed, #flexible-item-buttons { display: flex; align-items: center; }
#top-level-buttons-computed > yt-button-view-model, #flexible-item-buttons > yt-button-view-model, #button-shape { display: block; margin-left: 8px; }
.tonal { display: flex; align-items: center; justify-content: center; box-sizing: border-box; height: 40px; min-width: 40px; padding: 0 16px;
  border: 0; border-radius: 20px; background: rgba(0, 0, 0, .05); color: inherit; font: 500 14px Roboto, Arial, sans-serif; }
html[dark] .tonal { background: rgba(255, 255, 255, .1); }
.tonal.icon { width: 40px; padding: 0; }
.tonal svg { width: 24px; height: 24px; }
reel-action-bar-view-model { display: flex; flex-direction: column; align-items: center; width: 48px; position: absolute; left: 700px; top: 120px; }
reel-action-bar-view-model > * { display: flex; height: 78px; }
label.ytSpecButtonShapeWithLabelHost { display: flex; flex-direction: column; align-items: center; }
label .tonal.icon { width: 48px; height: 48px; padding: 0; border-radius: 24px; }
label > span { margin-top: 4px; font: 12px/18px Roboto, Arial, sans-serif; color: #0f0f0f; }
html[dark] label > span { color: #f1f1f1; }
pivot-button-view-model { width: 40px; height: 48px; background: #333; border-radius: 8px; }
.cards { display: flex; gap: 16px; }
ytd-rich-item-renderer { display: block; width: 320px; height: 240px; background: #eee; }`;

// 页面自己的脚本：假播放器、画那一排和那一列、换视频
const PAGE_SCRIPT = `(() => {
  const RESPONSES = ${JSON.stringify(RESPONSES)};
  const ORDER = ${JSON.stringify(ORDER)};
  const icon = '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="9" fill="currentColor"/></svg>';
  let current = '';
  let track = { languageCode: 'zh-CN', kind: '', vss_id: '.zh-CN' };
  localStorage.setItem('yt-player-caption-sticky-language', 'zh-CN');
  function player(el) {
    el.getPlayerResponse = () => RESPONSES[current] || null;
    el.getOption = (module, option) => (module === 'captions' && option === 'track' ? track : undefined);
    el.loadModule = () => {};
    el.setOption = (module, option, value) => {
      if (module !== 'captions' || option !== 'track') return;
      track = value || {};
      localStorage.setItem('yt-player-caption-sticky-language', track.languageCode || '');
      if (track.languageCode) fetch('/api/timedtext?v=' + current + '&lang=' + track.languageCode + (track.kind === 'asr' ? '&kind=asr' : '') + '&fmt=json3');
    };
  }
  const tonal = (label, words = '') => '<button class="tonal' + (words ? '' : ' icon') + '" aria-label="' + label + '">' + icon + words + '</button>';
  const row = () => '<segmented-like-dislike-button-view-model><div style="display:flex">' + tonal('与另外 678 人一起顶此视频', '678')
    + tonal('不喜欢此视频') + '</div></segmented-like-dislike-button-view-model>'
    + '<yt-button-view-model><button-view-model>' + tonal('分享') + '</button-view-model></yt-button-view-model>';
  function watch() {
    document.body.innerHTML = '<div id="movie_player" class="player"></div><ytd-watch-metadata><div id="title">Small models for notes</div>'
      + '<div id="top-row"><div id="owner">Made Up Channel</div><div id="actions"><div id="actions-inner"><div id="menu"><ytd-menu-renderer>'
      + '<div id="top-level-buttons-computed">' + row() + '</div>'
      + '<div id="flexible-item-buttons"><yt-button-view-model>' + tonal('下载') + '</yt-button-view-model>'
      + '<yt-button-view-model>' + tonal('保存到播放列表') + '</yt-button-view-model></div>'
      + '<yt-button-shape id="button-shape">' + tonal('其他操作') + '</yt-button-shape>'
      + '</ytd-menu-renderer></div></div></div></div></ytd-watch-metadata>'
      + '<button class="next" type="button">下一个视频</button>';
    player(document.querySelector('#movie_player'));
  }
  const item = (tag, label, words) => '<' + tag + '><label class="ytSpecButtonShapeWithLabelHost">' + tonal(label)
    + '<span>' + words + '</span></label></' + tag + '>';
  const column = () => item('like-button-view-model', '与另外 3.9万 人一起顶此视频', '3.9万') + item('button-view-model', '查看 484 条评论', '484')
    + item('toggle-button-view-model', '保存', '保存') + item('button-view-model', '分享', '分享') + item('button-view-model', '混剪', '混剪')
    + '<pivot-button-view-model></pivot-button-view-model>';
  function shorts() {
    document.body.innerHTML = '<ytd-shorts><div id="shorts-inner-container"><ytd-reel-video-renderer id="reel-video-renderer">'
      + '<div id="shorts-player" class="player" style="width:400px;height:700px"></div>'
      + '<reel-action-bar-view-model>' + column() + '</reel-action-bar-view-model>'
      + '</ytd-reel-video-renderer></div></ytd-shorts>';
    player(document.querySelector('#shorts-player'));
  }
  function start() {
    const path = location.pathname;
    if (path === '/watch') {
      current = new URLSearchParams(location.search).get('v');
      watch();
    } else if (path.startsWith('/shorts/')) {
      current = path.split('/')[2];
      shorts();
    } else {
      const card = (id) => '<ytd-rich-item-renderer data-id="' + id + '"></ytd-rich-item-renderer>';
      document.body.innerHTML = '<div class="cards">' + ORDER.map(card).join('') + '</div>';
    }
    window.ytReady = true;
  }
  // 视频页换视频：改地址、重画那一排（真 YouTube 会重画），发 yt-navigate-finish
  window.ytGo = (id) => {
    history.pushState({}, '', '/watch?v=' + id);
    current = id;
    document.querySelector('#top-level-buttons-computed').innerHTML = row();
    document.dispatchEvent(new CustomEvent('yt-navigate-finish'));
    return true;
  };
  window.ytTheme = (dark) => { document.documentElement.toggleAttribute('dark', dark); return true; };
  document.addEventListener('click', (event) => {
    if (event.target.closest('.next')) window.ytGo(ORDER[1]);
  });
  // Shorts 往下刷：改地址、重画那一列（页面上只有一列）
  document.addEventListener('keydown', (event) => {
    if (event.key !== 'ArrowDown' || !location.pathname.startsWith('/shorts/')) return;
    const at = ORDER.indexOf(current);
    if (at < 0 || at === ORDER.length - 1) return;
    current = ORDER[at + 1];
    history.pushState({}, '', '/shorts/' + current);
    document.querySelector('reel-action-bar-view-model').innerHTML = column();
  });
  start();
})();`;

function page() {
  return `<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="${POLICY}">
<title>仿 YouTube</title><style>${STYLE}</style>
<script>window.__blocked = []; document.addEventListener('securitypolicyviolation', (event) => window.__blocked.push(event.blockedURI));</script>
<script>window.ytInitialData = location.pathname === '/watch' ? ${JSON.stringify(fake.next(fake.videoId))} : null;</script>
</head><body><script src="/page.js"></script></body></html>`;
}

createServer((request, response) => {
  const url = new URL(request.url, "http://127.0.0.1");
  const send = (type, body) => {
    response.writeHead(200, { "content-type": `${type}; charset=utf-8` });
    response.end(body);
  };
  if (url.pathname === "/page.js") return send("text/javascript", PAGE_SCRIPT);
  if (url.pathname === "/api/timedtext") return send("application/json", JSON.stringify(fake.json3()));
  if (url.pathname === "/" || url.pathname === "/watch" || /^\/shorts\/[A-Za-z0-9_-]{11}$/.test(url.pathname)) return send("text/html", page());
  response.writeHead(404, { "content-type": "text/plain; charset=utf-8" });
  response.end("没有这一页");
}).listen(PORT, "127.0.0.1");
