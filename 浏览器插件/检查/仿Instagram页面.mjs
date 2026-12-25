#!/usr/bin/env node
// 检查用的仿 Instagram 页面（127.0.0.1:<端口>，端口由 跑检查.sh 挑一个空着的传进来）：帖子和评论照 仿Instagram数据.mjs（结构照真页面，内容是编的）。
// 和真的一样，页面自己用 fetch、XMLHttpRequest 去要数据（插件只在这些请求回来时看一眼），第一屏写在页面里：
//   /                      首页：两条帖子、一条广告、一块没有编号的推荐，每条底下那一排是网格；点「评论」盖上点开的那一层，换网址、不重新载入
//   /p/<编号>/             单独的帖子页：数据写在页面里；下面有一格「更多帖子」；DmadeLat010 那一条的评论晚一会儿才要来
//   /reels/<编号>/         整屏上下刷：两条同时摆着，右边各有一列；按向下键滚到下一条、换网址
//   /madeup_harbor/        作者主页：一格一格的，第二格网页手里只有封面
// 几种按钮条的大小照 2026-12-24 在登录以后的真页面上量的。左边那一列网站自己的图标、评论右边 12 的「赞」是用来看插件会不会认错的。
// 页面带安全规则只许从本机拿东西：帖子里的图片、视频地址一个也不真去连，谁去要了都记下来（检查核对插件没向 Instagram 多要东西）。
import { createServer } from "node:http";
import * as fake from "./仿Instagram数据.mjs";

const PORT = Number(process.argv[2]);
if (!PORT) throw new Error("用法：node 仿Instagram页面.mjs <端口>");

const SHEET = `body { margin: 0; background: #fff; color: rgb(12, 16, 20); font: 14px/18px -apple-system, sans-serif; }
html.dark body { background: #0c1014; color: rgb(245, 245, 245); }
nav { position: fixed; left: 0; top: 0; width: 72px; display: flex; flex-direction: column; gap: 32px; padding: 24px; box-sizing: border-box; }
svg { display: block; }
main { margin-left: 120px; }
article { width: 470px; margin-bottom: 24px; }
.pic { height: 200px; background: #ccd; }
.grid { display: grid; grid-template-columns: 1fr auto; align-items: center; width: 446px; height: 40px; margin: 0 12px; }
.grid .left { display: flex; align-items: center; gap: 16px; }
.grid .left > span { display: flex; align-items: center; gap: 8px; }
.row { display: flex; align-items: center; width: 499px; height: 55px; padding: 0 6px; box-sizing: border-box; border-top: 1px solid #dbdfe4; }
.row > span { display: flex; align-items: center; justify-content: center; width: 40px; height: 40px; }
.row > span:last-of-type { margin-left: auto; }
[role="dialog"] { position: fixed; inset: 20px 100px auto 200px; background: inherit; background-color: #fff; }
[role="dialog"] article { width: 499px; }
.said { display: flex; justify-content: space-between; height: 40px; }
.reels { height: 100vh; overflow: auto; }
.slide { position: relative; display: flex; align-items: flex-end; justify-content: center; gap: 16px; height: 100vh; }
.film { width: 300px; height: 90%; background: #223; }
.col { display: flex; flex-direction: column; align-items: center; width: 60px; padding-bottom: 40px; }
.col > .item { display: flex; flex-direction: column; align-items: center; margin-bottom: 20px; font-size: 12px; line-height: 16px; }
.col > .item b { margin-top: 4px; font-weight: 400; }
.tiles { display: flex; gap: 4px; }
.tile { display: block; width: 260px; height: 340px; background: #9ab; }`;
const POLICY = "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self'";

const CODES = {
  series: fake.seriesCode, single: fake.photoCode, ad: fake.adCode, reel: fake.reelCode, next: fake.nextReelCode, grid: fake.gridCode, thin: fake.thinCode,
  late: fake.lateCode,
};

// 页面自己的脚本：要数据、画页面、换网址、往下刷
const PAGE_SCRIPT = `(() => {
  const CODES = ${JSON.stringify(CODES)};
  const svg = (name, size = 24) => '<svg aria-label="' + name + '" width="' + size + '" height="' + size + '" viewBox="0 0 24 24">'
    + '<circle cx="12" cy="12" r="10" fill="none" stroke="currentColor"/></svg>';
  const NAMES = ['赞', '评论', '转发', '分享'];
  const form = (name, variables) => new URLSearchParams({ fb_api_req_friendly_name: name, variables: JSON.stringify(variables) });
  /** 首页、主页走 XMLHttpRequest，点开的走 fetch：真页面上两种都有 */
  const ask = (name, variables = {}) => new Promise((done) => {
    const x = new XMLHttpRequest(); x.open('POST', '/graphql/query'); x.onload = () => done(x.responseText); x.send(form(name, variables).toString());
  });
  const get = (name, variables = {}) => fetch('/api/graphql', { method: 'POST', body: form(name, variables) }).then((one) => one.text());
  const counted = (name, i) => '<span>' + svg(name) + (i * 7 + 12) + '</span>';
  const grid = () => '<section class="grid"><div class="left">' + NAMES.map(counted).join('') + '</div><div>' + svg('收藏') + '</div></section>';
  const row = () => '<section class="row">' + [...NAMES, '收藏'].map((name) => '<span>' + svg(name) + '</span>').join('') + '</section>';
  const post = (code) => '<article data-code="' + (code || 'none') + '"><a href="/madeup_harbor/">madeup_harbor</a> '
    + (code ? '<a href="/p/' + code + '/?made=1"><time>3 小时</time></a>' : '推荐') + '<div class="pic"></div>' + grid()
    + (code ? '<button class="open" type="button" data-open="' + code + '">查看全部评论</button>' : '') + '</article>';
  const column = () => '<div class="col">' + NAMES.map((name) => '<div class="item">' + svg(name) + '<b>62</b></div>').join('')
    + '<div class="item">' + svg('收藏') + '</div><div class="item">' + svg('更多') + '</div></div>';
  const tile = (code) => '<a class="tile" data-tile="' + code + '" href="/madeup_harbor/p/' + code + '/"><div></div></a>';
  const nav = '<nav>' + ['首页', 'Reels', '消息', '搜索', '发现', '通知'].map((name) => svg(name)).join('') + '</nav>';

  const slide = (code) => '<div class="slide" data-slide="' + code + '"><div class="film"></div>' + column() + '</div>';

  async function open(code) {
    history.pushState({}, '', '/p/' + code + '/');
    await get('MadePostQuery', { shortcode: code });
    await get('MadeCommentsQuery', { media_id: '7000000000000000010' });
    document.body.insertAdjacentHTML('beforeend', '<div role="dialog"><article><div class="pic"></div><div class="said">在哪个港口？' + svg('赞', 12)
      + '</div><button class="replies" type="button">展开回复</button>' + row() + '<button class="close" type="button">关闭</button></article></div>');
  }
  async function start() {
    const [kind, code] = location.pathname.split('/').filter(Boolean);
    if (!kind) {
      await ask('MadeFeedQuery');
      document.body.innerHTML = nav + '<main>' + [CODES.series, CODES.ad, '', CODES.single].map(post).join('') + '</main>';
    } else if (kind === 'p') {
      document.body.insertAdjacentHTML('beforeend', nav + '<main><div class="pic"></div>' + row() + '<div class="tiles">' + tile(CODES.grid) + '</div></main>');
      if (code === CODES.late) setTimeout(() => get('MadeCommentsQuery', { media_id: '7000000000000000090' }), 700);
    } else if (kind === 'reels') {
      await get('MadeReelsQuery');
      document.body.innerHTML = nav + '<div class="reels">' + [CODES.reel, CODES.next].map(slide).join('') + '</div>';
    } else {
      await ask('MadeProfileQuery');
      document.body.innerHTML = nav + '<main><div class="tiles">' + tile(CODES.grid) + tile(CODES.thin) + '</div></main>';
    }
    window.insReady = true;
  }
  document.addEventListener('click', async (event) => {
    if (event.target.closest('a')) { event.preventDefault(); window.linkClicks = (window.linkClicks || 0) + 1; }
    const code = event.target.closest('[data-open]')?.dataset.open;
    if (code) return open(code);
    if (event.target.closest('.replies')) {
      await get('MadeRepliesQuery', { media_id: '7000000000000000010', parent_comment_id: '11' });
      window.repliesLoaded = true;
    }
    if (event.target.closest('.close')) { document.querySelector('[role=dialog]').remove(); history.pushState({}, '', '/'); }
  });
  document.addEventListener('keydown', (event) => {
    if (event.key !== 'ArrowDown') return;
    document.querySelector('.reels').scrollTo({ top: innerHeight });
    history.replaceState({}, '', '/reels/' + CODES.next + '/');
  });
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start); else start();
})();`;

function page(written) {
  const data = written ? `<script type="application/json" data-sjs>${JSON.stringify(written).replace(/</g, "\\u003c")}</script>` : "";
  return `<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><title>仿 Instagram</title>
<meta http-equiv="Content-Security-Policy" content="${POLICY}"><style>${SHEET}</style>
<script>window.__blocked = []; document.addEventListener("securitypolicyviolation", (event) => window.__blocked.push(event.blockedURI));</script></head>
<body>${data}<script src="/page.js"></script></body></html>`;
}

const POSTS = { [fake.seriesCode]: fake.series, [fake.photoCode]: fake.single, [fake.lateCode]: fake.late };
const ANSWERS = {
  MadeFeedQuery: () => fake.feed,
  MadePostQuery: ({ shortcode }) => fake.one(POSTS[shortcode]),
  MadeCommentsQuery: () => fake.comments,
  MadeRepliesQuery: () => fake.replies,
  MadeReelsQuery: () => fake.reels,
  MadeProfileQuery: () => fake.profile,
};

createServer(async (request, response) => {
  const url = new URL(request.url, "http://127.0.0.1");
  const send = (type, body) => {
    response.writeHead(200, { "content-type": `${type}; charset=utf-8` });
    response.end(body);
  };
  if (url.pathname === "/page.js") return send("text/javascript", PAGE_SCRIPT);
  if (url.pathname === "/graphql/query" || url.pathname === "/api/graphql") {
    let body = "";
    for await (const chunk of request) body += chunk;
    const form = new URLSearchParams(body);
    return send("text/javascript", JSON.stringify(ANSWERS[form.get("fb_api_req_friendly_name")](JSON.parse(form.get("variables")))));
  }
  const code = /^\/p\/([^/]+)\/$/.exec(url.pathname)?.[1];
  const said = code === fake.lateCode ? [] : [fake.comment("21", "写在页面里的评论")];
  if (code) return send("text/html", page(POSTS[code] ? fake.embedded(POSTS[code], ...said) : null));
  if (url.pathname === "/" || url.pathname === "/madeup_harbor/" || url.pathname.startsWith("/reels/")) return send("text/html", page());
  response.writeHead(404, { "content-type": "text/plain; charset=utf-8" });
  response.end("没有这一页");
}).listen(PORT, "127.0.0.1");
