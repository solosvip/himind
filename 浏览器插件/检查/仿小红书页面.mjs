#!/usr/bin/env node
// 检查用的仿小红书页面（127.0.0.1:<端口>，端口由 跑检查.sh 挑一个空着的传进来）：页面数据照 仿小红书数据.mjs（结构照真页面，内容是编的）。
// 发现页（/explore）上几张卡片，点一张是页面换了网址、不重新载入，盖上那一篇的那一层（和真页面一样，铺在窗口里、不超出）；直接打开 /explore/<编号> 也是这一层。
// 那一层右栏底下那一排照 2026-12-16 在真页面上量的排（那一排只有图标那么宽、不铺满；点赞、收藏、评论三格各左右空 8px，分享那格 40px 宽、图标在正中；
// 页面里另有一份藏着的那一排）。保存按钮由装好的插件自己放上去，检查真点。只供 跑检查.sh 用。
// 页面带安全规则只许从本机拿东西：笔记表里的小红书图片地址一个也不真去连，谁去要了都记下来（检查核对插件没向小红书多要东西）。
import { createServer } from "node:http";
import * as fake from "./仿小红书数据.mjs";

const PORT = Number(process.argv[2]);
if (!PORT) throw new Error("用法：node 仿小红书页面.mjs <端口>");

const SHEET = `body { margin: 0; font: 14px -apple-system, "PingFang SC", sans-serif; color: #333; }
.feeds { display: flex; gap: 16px; padding: 16px; }
.feeds a.cover { display: block; width: 180px; height: 240px; background: #eee; color: #333; }
.note-detail-mask { position: fixed; inset: 0; display: flex; align-items: center; justify-content: center; background: rgba(0, 0, 0, .25); }
#noteContainer { display: flex; width: min(960px, calc(100vw - 32px)); height: calc(100vh - 32px); background: #fff; border-radius: 20px; overflow: hidden; }
.media-container { flex: 1; background: #f5f5f5; }
.interaction-container { display: flex; flex-direction: column; width: 440px; flex: none; }
.author-wrapper { height: 64px; padding: 0 24px; display: flex; align-items: center; }
.note-scroller { flex: 1; padding: 0 24px; }
.engage-bar { display: flex; padding: 16px 24px 24px; border-top: 1px solid #eee; }
.interact-container { display: block; }
.buttons { display: flex; margin-left: 4px; }
.left { display: flex; }
.like-wrapper, .collect-wrapper, .chat-wrapper { display: flex; align-items: center; padding: 0 8px; }
.count { margin-left: 4px; }
.share-wrapper { display: block; padding: 0 8px; }
svg.reds-icon { display: block; width: 24px; height: 24px; }
.hidden-copy { display: none; }
.close-circle { position: fixed; top: 16px; right: 16px; }`;
const POLICY = "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self'";

const icon = (name) => `<svg class="reds-icon ${name}" viewBox="0 0 24 24"><circle cx="12" cy="12" r="10" fill="currentColor"/></svg>`;
const bar = `<div class="interact-container"><div class="buttons engage-bar-style"><div class="left">
  <span class="like-wrapper">${icon("like-icon")}<span class="count">3.4万</span></span>
  <span class="collect-wrapper">${icon("collect-icon")}<span class="count">890</span></span>
  <span class="chat-wrapper">${icon("chat-icon")}<span class="count">2</span></span>
</div><div class="share-wrapper"><div class="share-icon-container">${icon("share-icon")}</div></div></div></div>`;

// 页面自己的脚本：卡片点了换网址、盖上那一层，关掉、后退拿掉那一层；直接打开笔记地址也盖上
const PAGE_SCRIPT = `(() => {
  const TITLES = ${JSON.stringify({ [fake.noteId]: "虚构的海边日落", [fake.secondId]: "虚构的第二篇", [fake.videoId]: "虚构的视频笔记", [fake.missingId]: "" })};
  const layer = (id) => '<div class="note-detail-mask"><div id="noteContainer" data-note="' + id + '"><div class="media-container"></div>'
    + '<div class="interaction-container"><div class="author-wrapper"><span class="username">虚构的博主</span></div>'
    + '<div class="note-scroller"><div id="detail-title">' + TITLES[id] + '</div></div>'
    + '<div class="hidden-copy">${bar.replace(/\n/g, "")}</div>'
    + '<div class="interactions engage-bar">${bar.replace(/\n/g, "")}</div></div></div>'
    + '<button class="close-circle" type="button">关闭</button></div>';
  function show() {
    document.querySelector('.note-detail-mask')?.remove();
    const id = location.pathname.split('/')[2];
    if (id && id in TITLES) document.body.insertAdjacentHTML('beforeend', layer(id));
  }
  document.addEventListener('click', (event) => {
    const card = event.target.closest('a.cover');
    if (card) { event.preventDefault(); history.pushState({}, '', card.getAttribute('href')); show(); return; }
    if (event.target.closest('.close-circle')) { history.pushState({}, '', '/explore'); show(); }
  });
  window.addEventListener('popstate', show);
  show();
  window.xhsReady = true;
})();`;

function page() {
  const cards = [fake.noteId, fake.secondId, fake.videoId, fake.missingId]
    .map((id) => `<a class="cover" data-note="${id}" href="/explore/${id}?xsec_token=FAKE-TOKEN&amp;xsec_source=pc_feed">${id.slice(-1)}</a>`).join("");
  return `<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><title>仿小红书</title>
<meta http-equiv="Content-Security-Policy" content="${POLICY}"><style>${SHEET}</style>
<script>window.__blocked = []; document.addEventListener("securitypolicyviolation", (event) => window.__blocked.push(event.blockedURI));
window.__INITIAL_STATE__ = ${JSON.stringify(fake.state())};</script></head>
<body><div id="app"><div class="feeds">${cards}</div></div><script src="/page.js"></script></body></html>`;
}

createServer((request, response) => {
  const path = new URL(request.url, "http://127.0.0.1").pathname;
  if (path === "/page.js") {
    response.writeHead(200, { "content-type": "text/javascript; charset=utf-8" });
    response.end(PAGE_SCRIPT);
    return;
  }
  if (path === "/explore" || /^\/explore\/[0-9a-f]{24}$/.test(path)) {
    response.writeHead(200, { "content-type": "text/html; charset=utf-8" });
    response.end(page());
    return;
  }
  response.writeHead(404, { "content-type": "text/plain; charset=utf-8" });
  response.end("没有这一页");
}).listen(PORT, "127.0.0.1");
