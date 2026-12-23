#!/usr/bin/env node
// 检查用的仿抖音页面（127.0.0.1:<端口>，端口由 跑检查.sh 挑一个空着的传进来）：作品和评论照 仿抖音数据.mjs（结构照真页面，内容是编的）。
// 和真抖音一样，页面载入后自己用 XMLHttpRequest 去要作品详情、评论、推荐列表（插件只在这些请求回来时看一眼）：
//   /video/<编号>         直接打开的作品页：视频下面那一横排（点赞、评论、收藏、分享），点「展开回复」再去要第一条评论的回复；
//   /jingxuan             精选：几张卡片，点一张是页面换了网址（?modal_id=<编号>）、不重新载入，盖上那一层；直接打开带 modal_id 的地址也是这一层；
//   /?recommend=1         推荐：一条一屏往下排，按向下键换到下一条。
//   /?recommend=2         自动保存（第 04 张）用的另一页推荐：两条都没存过的视频，一样按向下键换。
//   /note/<编号>          直接打开的图文作品页（第 06 张）：不另去要作品详情，作品写在网页自带的页面流里（self.__pace_f）；
//                         右边一竖列在图片那一块（note-detail）里，「当前在放」的标记在右边相关推荐那一栏上、不包着那一列（照真页面）。
// 那一层和推荐里当前在放的那一条标着 data-e2e="feed-active-video"、编号写在 data-e2e-vid（别的条是 feed-video），右边一竖列里有
// 评论（feed-comment-icon）、分享（video-player-share，包在一项里）；直接打开的作品页那一横排的分享是 video-share-icon-container。
// 这些记号、尺寸照 2026-12-16、17 在真页面上量的；窗口矮时真抖音换成小一号的那一列，这里给 html 加上 compact 就是那个样子。
// 保存按钮由装好的插件自己放上去，检查真点。只供 跑检查.sh 用。
// 页面带安全规则只许从本机拿东西：作品里的抖音图片、视频地址一个也不真去连，谁去要了都记下来（检查核对插件没向抖音多要东西）。
import { createServer } from "node:http";
import * as fake from "./仿抖音数据.mjs";

const PORT = Number(process.argv[2]);
if (!PORT) throw new Error("用法：node 仿抖音页面.mjs <端口>");

const SHEET = `body { margin: 0; background: #161823; color: #fff; font: 15px/23px "PingFang SC", sans-serif; }
.cards { display: flex; gap: 16px; padding: 16px; }
.cards a.card { display: block; width: 180px; height: 240px; background: #252632; color: #fff; }
.player { height: 480px; background: #000; }
.detail-info { padding: 16px 24px; }
.row { display: flex; align-items: center; }
.row > div { display: flex; align-items: center; height: 46px; font-weight: 500; }
.row > div + div { margin-left: 24px; }
.row .ic { display: flex; align-items: center; justify-content: center; width: 42px; height: 42px; }
.row .ic svg { width: 28px; height: 28px; }
.mask { position: fixed; inset: 0; background: #161823; }
.slide { position: relative; height: 100vh; }
.slide .player { height: 100%; }
.column { position: absolute; right: 16px; bottom: 64px; display: flex; flex-direction: column; align-items: center; }
.column > .item { display: flex; flex-direction: column; align-items: center; width: 53px; height: 78.4px; padding-top: 12px; box-sizing: border-box; }
.column .item svg, .column [data-e2e="video-player-share"] svg { display: block; width: 36px; height: 36px; }
.column .count { margin-top: 6.4px; }
html.compact .column > .item { height: 59px; padding-top: 5.6px; }
html.compact .column .item svg, html.compact .column [data-e2e="video-player-share"] svg { width: 24.8px; height: 24.8px; }
html.compact .column .count { margin-top: 5.6px; font-size: 12px; }
[data-e2e="video-player-share"] { display: flex; flex-direction: column; align-items: center; }
.close { position: fixed; top: 16px; left: 16px; }
.note { position: relative; height: 100vh; margin-right: 344px; }
.note .player { height: 100%; }
.side { position: fixed; top: 0; right: 0; width: 312px; height: 100vh; }
.expand { margin: 16px 24px; }`;
const POLICY = "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self'";

// 页面自己的脚本：要数据、画页面、换网址、往下刷
const PAGE_SCRIPT = `(() => {
  const svg = '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="10" fill="currentColor"/></svg>';
  const get = (url) => new Promise((done) => { const x = new XMLHttpRequest(); x.open('GET', url); x.onload = () => done(x.responseText); x.send(); });
  const column = () => '<div class="column"><div class="item avatar">' + svg + '</div>'
    + '<div class="item" data-e2e="video-player-digg">' + svg + '<div class="count">3.4万</div></div>'
    + '<div class="item" data-e2e="feed-comment-icon">' + svg + '<div class="count">2637</div></div>'
    + '<div class="item" data-e2e="video-player-collect">' + svg + '<div class="count">890</div></div>'
    + '<div class="item TklbXo3X"><div data-e2e="video-player-share">' + svg + '<div class="count">55</div></div></div>'
    + '<div class="item more">' + svg + '</div></div>';
  const slide = (id, active) => '<div class="slide" data-e2e="' + (active ? 'feed-active-video' : 'feed-video') + '" data-e2e-vid="' + id + '">'
    + '<div class="player"></div>' + column() + '</div>';
  async function load(id) {
    await get('/aweme/v1/web/aweme/detail/?aweme_id=' + id + '&device_platform=webapp');
    await get('/aweme/v1/web/comment/list/?aweme_id=' + id + '&cursor=0&count=5');
  }
  async function modal() {
    document.querySelector('.mask')?.remove();
    const id = new URLSearchParams(location.search).get('modal_id');
    if (!id) return;
    await load(id);
    document.body.insertAdjacentHTML('beforeend', '<div class="mask">' + slide(id, true) + '<button class="close" type="button">关闭</button></div>');
  }
  async function start() {
    const path = location.pathname;
    if (path.startsWith('/note/')) {
      const id = path.split('/')[2];
      document.body.innerHTML = '<div class="note" data-e2e="note-detail"><div class="player"></div>' + column() + '</div>'
        + '<div class="side"><div data-e2e="feed-active-video" data-e2e-vid="' + id + '">相关推荐</div></div>';
    } else if (path.startsWith('/video/')) {
      const id = path.split('/')[2];
      await load(id);
      document.body.innerHTML = '<div class="player"></div><div class="detail-info" data-e2e="detail-video-info"><div class="pWR86eZK"><div class="row">'
        + '<div class="o2tLobnl"><span class="ic">' + svg + '</span><span>3.4万</span></div>'
        + '<div class="o2tLobnl"><span class="ic">' + svg + '</span><span>2637</span></div>'
        + '<div class="o2tLobnl"><span class="ic">' + svg + '</span><span>890</span></div>'
        + '<div class="bJX7d7PL o2tLobnl" data-e2e="video-share-icon-container"><span class="ic">' + svg + '</span><span>55</span></div>'
        + '</div></div></div><button class="expand" type="button">展开回复</button>';
      document.querySelector('.expand').addEventListener('click', async () => {
        await get('/aweme/v1/web/comment/list/reply/?item_id=' + id + '&comment_id=c1&cursor=0&count=3');
        window.repliesLoaded = true;
      });
    } else if (path === '/jingxuan') {
      document.body.innerHTML = '<div class="cards">' + ${JSON.stringify([fake.videoId, fake.missingId])}
        .map((id) => '<a class="card" data-id="' + id + '" href="/jingxuan?modal_id=' + id + '">' + id + '</a>').join('') + '</div>';
      await modal();
    } else if (new URLSearchParams(location.search).get('recommend') === '2') {
      // 自动保存（第 04 张）用的另一页推荐：两条都没存过
      await get('/aweme/v2/web/module/feed/?module_id=3003101&count=10&auto=1');
      document.body.innerHTML = ${JSON.stringify(fake.autoIds)}.map((id, at) => slide(id, at === 0)).join('');
    } else {
      await get('/aweme/v2/web/module/feed/?module_id=3003101&count=10');
      document.body.innerHTML = slide(${JSON.stringify(fake.secondId)}, true) + slide(${JSON.stringify(fake.imagesId)}, false);
    }
    window.dyReady = true;
  }
  document.addEventListener('click', async (event) => {
    const card = event.target.closest('a.card');
    if (card) { event.preventDefault(); history.pushState({}, '', card.getAttribute('href')); await modal(); window.dyShown = card.dataset.id; return; }
    if (event.target.closest('.close')) { history.pushState({}, '', '/jingxuan'); await modal(); }
  });
  window.addEventListener('popstate', modal);
  // 往下刷：当前那一条的标记换到下一条（抖音换的是 data-e2e 这个标记），滚过去
  document.addEventListener('keydown', (event) => {
    if (event.key !== 'ArrowDown') return;
    const slides = [...document.querySelectorAll('.slide')];
    const at = slides.findIndex((one) => one.dataset.e2e === 'feed-active-video');
    if (at < 0 || at === slides.length - 1) return;
    slides[at].dataset.e2e = 'feed-video';
    slides[at + 1].dataset.e2e = 'feed-active-video';
    slides[at + 1].scrollIntoView();
  });
  start();
})();`;

/** 图文作品页自带的页面流：和真页面一样一段一段写在网页里的小脚本，push 进 self.__pace_f */
function stream(id) {
  const push = (one) => `<script>(self.__pace_f = self.__pace_f || []).push(${JSON.stringify(one).replace(/</g, "\\u003c")})</script>`;
  return fake.stream(id).map(push).join("");
}

function page(id) {
  return `<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><title>仿抖音</title>
<meta http-equiv="Content-Security-Policy" content="${POLICY}"><style>${SHEET}</style>
<script>window.__blocked = []; document.addEventListener("securitypolicyviolation", (event) => window.__blocked.push(event.blockedURI));</script></head>
<body>${id ? stream(id) : ""}<script src="/page.js"></script></body></html>`;
}

const API = {
  "/aweme/v1/web/aweme/detail/": (query) => fake.detail(query.get("aweme_id")),
  "/aweme/v1/web/comment/list/": (query) => fake.comments(query.get("aweme_id")),
  "/aweme/v1/web/comment/list/reply/": (query) => fake.replies(query.get("item_id")),
  "/aweme/v2/web/module/feed/": (query) => (query.get("auto") === "1" ? fake.autoFeed() : fake.feed()),
};

createServer((request, response) => {
  const url = new URL(request.url, "http://127.0.0.1");
  const send = (type, body) => {
    response.writeHead(200, { "content-type": `${type}; charset=utf-8` });
    response.end(body);
  };
  if (url.pathname === "/page.js") return send("text/javascript", PAGE_SCRIPT);
  if (API[url.pathname]) return send("application/json", JSON.stringify(API[url.pathname](url.searchParams)));
  const note = /^\/note\/(\d+)$/.exec(url.pathname);
  if (note) return send("text/html", page(note[1] === fake.noteId ? note[1] : null));
  if (url.pathname === "/" || url.pathname === "/jingxuan" || /^\/video\/\d+$/.test(url.pathname)) return send("text/html", page());
  response.writeHead(404, { "content-type": "text/plain; charset=utf-8" });
  response.end("没有这一页");
}).listen(PORT, "127.0.0.1");
