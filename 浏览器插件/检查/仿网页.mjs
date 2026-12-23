// 仿的普通网页（网页这条线第 02 张的检查）：内容全是编的。
//   /post     一篇文章：导航、侧栏、页脚、推荐都在；标题后面粘着网站名；图是懒加载的（还没滚到，是一个小占位）；正文里有一张小表情、「如下：」后面一个短列表、代码、表格；
//             网页自己的样式故意很霸道（所有元素、所有按钮都改），看改不改得到小圆钮；自己角上也有一颗按钮
//   /next     站内跳转到的另一篇（不刷新页面，点「下一篇」）
//   /board    没有正文的应用类网页（几个数字和按钮）
//   /corner   右下角自己带着一列按钮，过一会儿还会再冒出来一颗
//   /feed.xml 不是网页，不该有小圆钮
//   /framed   内容在框里的网页（claude.ai 的 Artifact 这类）：分享用的标题、简介是全站通用的，外层只有一句话，大框是另一个来源的 /inside；
//             那个框自己会动（/move.js），还取一份数据文件（/steps.json）、向网站要一回数据（/api/next，/asked 说要过几回）（第 09 张）
//   /ad       和 /framed 一样，只是那个大框自称是广告，里面的字不算正文
import http from "node:http";

const PORT = Number(process.argv[2]);
const PIXEL = Buffer.from("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==", "base64");
const long = (what) => `${what}，这一段是编出来凑长度的话，好让取正文的那一份认得出哪里是文章。`.repeat(3);

const BULLY = `
  * { letter-spacing: 2px; } div { margin: 7px !important; }
  button, button:hover { background: hotpink !important; width: 300px !important; border: 9px solid red !important; }
  svg { width: 90px !important; } html > * { opacity: .5; } :host { display: none; }
  body { font: 16px/1.7 -apple-system, sans-serif; margin: 0; } main { width: 640px; margin: 0 auto; }
  nav, aside, footer { padding: 16px; background: #f4f4f4; }
  .top { position: fixed; right: 20px; bottom: 24px; }
`;

const head = (title, more = "") => `<!doctype html><html lang="zh"><head><meta charset="utf-8"><title>${title}</title><style>${BULLY}</style>${more}</head>`;

const POST = head("编的一篇：笔记写短一点 - 编的博客", `
  <meta name="author" content="张三"><meta name="description" content="一句话说说为什么要写短">
  <meta property="article:published_time" content="2026-12-15T20:00:00+08:00"><meta property="og:image" content="/cover.png">
  <link rel="icon" href="/icon.svg" type="image/svg+xml"><link rel="icon" sizes="32x32" href="/icon-32.png">
  <link rel="apple-touch-icon" href="/touch.png">`) + `
<body><nav><a href="/">首页</a> <a href="/about">关于这个网站</a></nav>
<main><article><h1>编的一篇：笔记写短一点</h1>
<p>${long("开头")}见<a href="/more">这一篇</a>。</p>
<p><img src="data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7" data-src="/photo.png" alt="编的图"></p>
<p>好处如下：</p><ul><li>找得到</li><li>看得完</li></ul>
<h2>为什么</h2><p>${long("第二段")}笑<img src="/smile.png" width="20" height="20" alt="笑脸"></p>
<pre><code>let a = 1 &lt; 2</code></pre>
<table><tr><th>名字</th><th>几个字</th></tr><tr><td>短的</td><td>100</td></tr></table>
<p>${long("最后一段")}</p></article></main>
<aside><h3>推荐阅读</h3><a href="/a">不相干的一篇</a></aside><footer>页脚：版权所有</footer>
<button class="top" onclick="window.siteClicks = (window.siteClicks || 0) + 1">回到顶部</button>
<button id="next" onclick="next()">下一篇</button>
<script>
  function next() {
    history.pushState({}, '', '/next?utm_source=post');
    document.title = '下一篇 - 编的博客';
    document.querySelector('h1').textContent = '下一篇';
  }
  // 网页读完以后，除了小圆钮那一个标签，别的动了几处
  window.changes = 0;
  const mine = (one) => one.type === 'childList' && [...one.addedNodes, ...one.removedNodes].every((node) => node.localName === 'himind-dot');
  document.addEventListener('DOMContentLoaded', () => new MutationObserver((all) => { window.changes += all.filter((one) => !mine(one)).length; })
    .observe(document, { subtree: true, childList: true, attributes: true, characterData: true }));
</script>
</body></html>`;

const BOARD = head("今天的看板") + `<body><div id="app"><button>刷新</button><div>待办 3</div><div>已完成 12</div>
<div>${Array.from({ length: 60 }, (_, n) => `<button>第 ${n} 格</button>`).join("")}</div></div></body></html>`;

// 右下角自带一列按钮的网站（网页这条线第 04 张）：离底 100、高 60；late() 是过一会儿才冒出来的客服，摞在它们上面
const CORNER = head("角上有按钮的网页") + `<style>
  .mine{position:fixed;right:16px;width:48px;background:#fc6}
  header{position:sticky;top:0;height:60px;background:#eee}
</style><body><header>顶栏</header><article><h1>角上有按钮的网页</h1><p>${long("正文")}</p></article>
<section class="mine" style="bottom:100px;height:60px">回到顶部</section>
<script>
  window.menus = 0;
  document.addEventListener('contextmenu', () => { window.menus += 1; });
  window.late = (bottom) => {
    const one = document.createElement('section');
    one.className = 'mine';
    one.style.cssText = 'height:40px;bottom:' + bottom + 'px';
    document.body.append(one);
  };
</script></body></html>`;

// 框里那一页换个来源（localhost 和 127.0.0.1 算两个），外层的脚本读不到它
const FRAMED = (id) => head("编的示意图", `
  <meta property="og:title" content="Made Artifact"><meta property="og:description" content="全站一个样的简介">
  <meta name="apple-mobile-web-app-title" content="编的示意图"><meta property="og:image" content="/cover.png">`)
  + `<body><header>编的示意图</header><p>内容由用户生成且未经核实。</p>
<iframe id="${id}" src="http://localhost:${PORT}/inside" style="display:block;width:100%;height:80vh;border:0"></iframe></body></html>`;

const INSIDE = head("框里的一页") + `<body><article><h1>编的框里大标题</h1><p>${long("框里第一段")}</p><p>${long("框里第二段")}</p></article>
<script src="/move.js"></script></body></html>`;

const MOVE = `
  const box = document.createElement('div');
  box.style.cssText = 'position:fixed;left:0;bottom:0;width:240px;height:240px;background:#e5486f';
  document.body.append(box);
  let step = 0;
  setInterval(() => { step += 1; box.style.transform = 'translateX(' + step % 5 * 120 + 'px)'; }, 100);
  fetch('/steps.json');
  fetch('/api/next');
`;
let asked = 0;

http.createServer((request, response) => {
  const { pathname } = new URL(request.url, "http://x");
  const send = (type, body) => response.writeHead(200, { "content-type": type }).end(body);
  if (pathname === "/post" || pathname === "/next") return send("text/html; charset=utf-8", POST);
  if (pathname.startsWith("/corner")) return send("text/html; charset=utf-8", CORNER);
  if (pathname === "/board") return send("text/html; charset=utf-8", BOARD);
  if (pathname === "/framed") return send("text/html; charset=utf-8", FRAMED("frame-content"));
  if (pathname === "/ad") return send("text/html; charset=utf-8", FRAMED("google_ads_1"));
  if (pathname === "/inside") return send("text/html; charset=utf-8", INSIDE);
  if (pathname === "/move.js") return send("text/javascript; charset=utf-8", MOVE);
  if (pathname === "/steps.json") return send("application/json", "[1,2,3]");
  if (pathname === "/api/next") return send("application/json", `{"asked":${(asked += 1)}}`);
  if (pathname === "/asked") return send("text/plain", String(asked));
  if (pathname === "/feed.xml") return send("text/xml; charset=utf-8", "<rss><channel><title>不是网页</title></channel></rss>");
  if (pathname.endsWith(".png")) return send("image/png", PIXEL);
  response.writeHead(404).end();
}).listen(PORT, "127.0.0.1");
