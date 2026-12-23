#!/usr/bin/env node
// 端到端检查用的仿推特页面（127.0.0.1:<端口>，端口由 跑检查.sh 挑一个空着的传进来）：页面结构、操作栏尺寸和层叠方式照真推特搭
// （2026-12 起推特换了新网页 x-web，这里照新版搭：卡片 role="none"、时间不是 <time>、操作栏每格一个方格），
// 数据是 仿推特数据.mjs 里编的新版推文。只供 跑检查.sh 用，不读任何真实资料。
import { createServer } from "node:http";
import * as fake from "./仿推特数据.mjs";

const PORT = Number(process.argv[2]);
if (!PORT) throw new Error("用法：node 仿推特页面.mjs <端口>");
const t = fake.newTweet;

const home = fake.homeTimeline([
  fake.entry(t(100, { handle: "tester_a", photos: 1, quote: t(160, { handle: "quoted_a" }) })),
  fake.entry(t(600, { handle: "quoter", quote: t(601, { handle: "quoted" }) })),
  fake.entry(t(300, { handle: "reposter", retweetOf: t(301, { handle: "origin" }) })),
  fake.entry(t(700, { handle: "writer", article: "preview" })),
  fake.entry(fake.limited(t(102, { handle: "limited", note: "被推特包了一层的长推文全文" }))),
  fake.entry(t(801, { conversation: 800, replyTo: 800, handle: "replier" })),
  fake.entry(t(900, { handle: "advertiser" }), { promoted: true }),
  fake.recommendedUser("someone"),
]);
const responses = {
  HomeTimeline: () => home,
  HomeLatestTimeline: () => fake.homeTimeline([fake.entry(t(200, { handle: "newer" }))]),
  UserTweets: () => fake.userTweets([fake.entry(t(400, { handle: "already" }))]),
  SearchTimeline: () => fake.homeTimeline([fake.entry(t(500, { handle: "offline" })), fake.entry(t(501, { handle: "offline" }))]),
  // 新版长文页（2026-12 真长文页上看的）：先来一份只带开头的推文，全文另外单独送来（编号只在外面一层），评论那份里又是只带开头的。
  TweetResultByRestId: () => fake.restIdResult(700, t(700, { handle: "writer", article: "preview" })),
  ArticleBody: () => fake.restIdResult(700, fake.articleBody(700, { handle: "writer" })),
  TweetDetail: (query) => {
    if (query.get("focal") === "700") {
      const replies = fake.thread([t(701, { conversation: 700, replyTo: 700 }), t(702, { conversation: 700, replyTo: 700 })]);
      return fake.tweetDetail([fake.entry(t(700, { handle: "writer", article: "preview" })), replies]);
    }
    if (query.get("route") === "1") return fake.tweetDetail([fake.entry(t(201, { conversation: 100, replyTo: 100, handle: "replier" }))]);
    // 对话 100：作者自己接着发的 105（推文串第二条），加上别人的评论 103、104。
    return fake.tweetDetail([
      fake.entry(t(100, { handle: "tester_a", photos: 1, quote: t(160, { handle: "quoted_a" }) })),
      fake.thread([t(105, { conversation: 100, replyTo: 100, handle: "tester_a" })]),
      fake.thread([t(103, { conversation: 100, replyTo: 100 }), t(104, { conversation: 100, replyTo: 100 })]),
    ]);
  },
};
// 直接打开一条推文的链接：新版推特不发请求，数据跟着网页送来（页面里一段 JSON，推特自己 JSON.parse 拆开）。
const direct = fake.tweetDetail([
  fake.entry(t(150, { handle: "direct", photos: 1 })),
  fake.thread([t(151, { conversation: 150, replyTo: 150, handle: "other" })]),
]);
const embedded = JSON.stringify(direct).replace(/</g, "\\u003c");

// 新版真推特操作栏（2026-12）：高 20px、两头各比正文宽出 8px，回复、转推、喜欢三个等分格，最后一格里 Grok、书签、分享各占一个
// 36px 的方格、挨着不留空；图标 18.75px。详情页主推文的方格 40px、图标 20px。
const PAGE = String.raw`<!doctype html><meta charset=utf-8><title>仿推特 · 插件检查</title>
<style>
body{margin:0;font:15px/20px -apple-system,sans-serif;color:#0f1419;background:#fff}
#controls{position:fixed;left:0;top:0;width:220px;padding:8px;display:grid;gap:6px;z-index:5;background:#f7f9f9}
#timeline{position:relative;margin-left:260px;width:598px;min-height:3000px}
.cell-row{position:absolute;left:0;right:0;background:#fff;border-bottom:1px solid #eff3f4}
article{display:block;padding:12px 16px}
.quote{position:relative;border:1px solid #cfd9de;border-radius:16px;padding:12px;margin-top:12px}
.quote .cover{position:absolute;inset:0}
.media{position:relative;height:120px;margin-top:12px;background:#000;border-radius:16px}
.media a{position:absolute;left:12px;bottom:12px;color:#fff}
.title{font-size:31px;line-height:36px;margin:12px 0}
.body{height:600px}
.bar{display:flex;justify-content:space-between;align-items:center;height:20px;min-height:20px;width:calc(100% + 16px);margin:12px -8px 0;overflow:visible}
.grow{flex:1 1 0%;min-width:0}.box{display:flex;flex-shrink:0;align-items:center}
.bar button{display:flex;align-items:center;background:none;border:0;padding:0;margin:0;color:#666;font:13px/16px sans-serif;cursor:pointer}
.pill{display:flex;align-items:center;justify-content:center;height:36px;min-width:36px;border-radius:9999px}
.grow .pill{justify-content:flex-start;padding:0 10px}
.bar svg{width:18.75px;height:18.75px;fill:currentColor}
.focal .bar .pill,.longform .bottom .pill{height:40px;min-width:40px}
.focal .bar svg,.longform .bottom svg{width:20px;height:20px}
</style>
<div id=controls>
<button id=enter-detail>进入详情</button><button id=enter-article>进入长文页</button><button id=back-home>返回首页（不请求）</button>
<button id=load-fetch>用 fetch 加载新卡片</button><button id=load-already>加载已收过卡片</button><button id=load-offline>加载离线卡片</button><button id=reuse>复用第一张卡片</button><button id=relink>只改第一张卡片的链接</button>
</div>
<main id=timeline></main>
<script type="application/json" id="embedded">${embedded}</script>
<script>
const timeline = document.querySelector("#timeline");
window.cardClickCount = 0; window.shortcutCount = 0; window.graphqlCount = 0;
document.addEventListener("keydown", (event) => { if (event.key === "Enter") window.shortcutCount++; });
let homeCells = [];
const icon = '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="9"/></svg>';
function pill(count) { return '<span class="pill">' + icon + (count ? "<span>1</span>" : "") + "</span>"; }
function bar(extra = "") {
  const cell = (action) => '<div class="grow" data-engagement-action="' + action + '"><button aria-label="' + action + '">' + pill(true) + "</button></div>";
  const grok = '<button aria-label="Explain this post">' + pill() + "</button>";
  const bookmark = '<div><span data-engagement-action="bookmark"><button aria-label="Bookmark">' + pill() + "</button></span></div>";
  const share = '<button data-engagement-action="share" aria-label="Share">' + pill() + "</button>";
  const counted = cell("reply") + cell("retweet") + cell("like");
  return '<div role="group" class="bar ' + extra + '">' + counted + '<div class="box">' + grok + bookmark + share + "</div></div>";
}
function handleOf(raw) { const u = raw.core.user_results.result; return (u.core && u.core.screen_name) || u.legacy.screen_name; }
function unwrap(raw) { return raw.tweet || raw; }
function own(raw) { return "/" + handleOf(raw) + "/status/" + raw.rest_id; }
function card(raw0, promoted, focal) {
  const raw = unwrap(raw0);
  const shown = raw.legacy.retweeted_status_results ? unwrap(raw.legacy.retweeted_status_results.result) : raw;
  const time = promoted ? "<span>Ad</span>" : '<span><a href="' + own(shown) + '">2h</a></span>';
  // 引用卡整张是 role="link"，里面盖着一个指向被引用那条的空链接；视频上那行「来自某某」也是推文链接：都不是本条。
  const q = shown.quoted_tweet_results && unwrap(shown.quoted_tweet_results.result);
  const quoted = q ? '<div role="link" class="quote"><a class="cover" href="' + own(q) + '"></a><span>@' + handleOf(q) + "</span> <span>Oct 22</span><div>"
    + q.details.full_text + "</div></div>" : "";
  const from = '<a href="/somebody/status/999">来自 @somebody</a>';
  const media = shown.media_entities2.length ? '<div role="group" data-press-control aria-label="Video" class="media">' + from + "</div>" : "";
  const social = shown !== raw ? '<div><a href="/' + handleOf(raw) + '">' + handleOf(raw) + " reposted</a></div>" : "";
  const text = shown.article ? "<div>" + shown.article.article_results.result.title + "</div>" : "<div>" + shown.details.full_text + "</div>";
  const head = '<div><a href="/' + handleOf(shown) + '">@' + handleOf(shown) + "</a> · " + (focal ? "" : time) + "</div>";
  // 详情页主推文的时间在底下，前面还有正文里的「9:16」（?t=）和浏览数（/analytics）两个带尾巴的链接。
  const link = (tail, words) => '<a href="' + own(shown) + tail + '">' + words + "</a>";
  const stamp = focal ? "<div>" + link("?t=556", "9:16") + " " + link("", "8:00 AM · Oct 22, 2026") + " " + link("/analytics", "10 Views") + "</div>" : "";
  const open = '<article role="none" data-case="' + shown.rest_id + '" class="' + (focal ? "focal" : "") + '">';
  return open + social + head + text + media + quoted + stamp + bar() + "</article>";
}
function longform(raw, full) {
  const a = full.article.article_results.result;
  const head = '<div><a href="/writer">@writer</a> · <span><a href="' + own(raw) + '">2h</a></span></div>';
  const body = '<div class="body">' + a.content_state.blocks.map((b) => b.text).join("<br>") + "</div>";
  const read = '<article role="none"><div class="title">' + a.title + "</div>" + bar("top") + body + bar("bottom") + "</article>";
  return '<article role="none" data-case="' + raw.rest_id + '" class="longform">' + head + read + "</article>";
}
function layout() { let y = 0; for (const cell of timeline.children) { cell.style.transform = "translateY(" + y + "px)"; y += cell.offsetHeight; } }
function addCell(html) {
  const cell = document.createElement("div"); cell.className = "cell-row"; cell.innerHTML = html;
  cell.querySelector("article").addEventListener("click", () => window.cardClickCount++);
  timeline.append(cell); layout();
}
function entriesOf(json) {
  const out = []; const visit = (v, promoted) => { if (!v || typeof v !== "object") return;
    if (v.itemContent && v.itemContent.tweet_results) { out.push([v.itemContent.tweet_results.result, Boolean(v.itemContent.promotedMetadata)]); return; }
    if (v.tweetResult) { out.push([v.tweetResult.result, false]); return; }
    if (v.tweet_result_by_rest_id) { out.push([v.tweet_result_by_rest_id.result, false]); return; }
    for (const child of Object.values(v)) visit(child, promoted); };
  visit(json, false); return out;
}
function xhr(op, query = "") {
  return new Promise((resolve) => {
    window.graphqlCount++; const r = new XMLHttpRequest(); r.open("GET", "/i/api/graphql/fake/" + op + query);
    r.responseType = "json"; r.onload = () => resolve(r.response); r.send();
  });
}
function renderFeed(json) { for (const [raw, promoted] of entriesOf(json)) addCell(card(raw, promoted, false)); }
if (location.pathname === "/direct/status/150") {
  const items = entriesOf(JSON.parse(document.getElementById("embedded").textContent));
  addCell(card(items[0][0], false, true)); items.slice(1).forEach(([raw]) => addCell(card(raw, false, false))); window.directReady = true;
} else {
  xhr("HomeTimeline").then(renderFeed).then(() => { window.homeReady = true; });
}
document.querySelector("#enter-detail").onclick = async () => {
  homeCells = [...timeline.children]; history.pushState({}, "", "/tester_a/status/100"); timeline.replaceChildren();
  const json = await xhr("TweetDetail", "?focal=100"); const items = entriesOf(json);
  addCell(card(items[0][0], false, true)); items.slice(1).forEach(([raw]) => addCell(card(raw, false, false))); window.detailReady = true;
};
document.querySelector("#enter-article").onclick = async () => {
  homeCells = homeCells.length ? homeCells : [...timeline.children]; history.pushState({}, "", "/writer/status/700"); timeline.replaceChildren();
  const one = await xhr("TweetResultByRestId", "?id=700"); const body = await xhr("ArticleBody", "?id=700");
  addCell(longform(entriesOf(one)[0][0], entriesOf(body)[0][0]));
  const json = await xhr("TweetDetail", "?focal=700"); entriesOf(json).slice(1).forEach(([raw]) => addCell(card(raw, false, false))); window.articleReady = true;
};
document.querySelector("#back-home").onclick = () => { history.pushState({}, "", "/home"); timeline.replaceChildren(...homeCells); layout(); };
document.querySelector("#load-fetch").onclick = async () => { window.graphqlCount++; const json = await (await fetch("/i/api/graphql/fake/HomeLatestTimeline")).json(); renderFeed(json); };
document.querySelector("#load-already").onclick = async () => renderFeed(await xhr("UserTweets"));
document.querySelector("#load-offline").onclick = async () => renderFeed(await xhr("SearchTimeline"));
document.querySelector("#reuse").onclick = async () => {
  history.pushState({}, "", "/route-test"); const json = await xhr("TweetDetail", "?route=1");
  const raw = entriesOf(json)[0][0]; const article = timeline.firstElementChild.querySelector("article");
  const fresh = document.createElement("div"); fresh.innerHTML = card(raw, false, false);
  article.dataset.case = raw.rest_id; article.replaceChildren(...fresh.firstElementChild.childNodes); layout();
};
document.querySelector("#relink").onclick = () => {
  const article = timeline.firstElementChild.querySelector("article");
  article.querySelector("a[href*='/status/']").setAttribute("href", "/replier/status/202"); article.dataset.case = "202";
};
</script>`;

createServer((request, response) => {
  const url = new URL(request.url, `http://127.0.0.1:${PORT}`);
  const op = url.pathname.match(/\/graphql\/fake\/(\w+)$/)?.[1];
  if (op && responses[op]) {
    const body = JSON.stringify(responses[op](url.searchParams));
    response.writeHead(200, { "Content-Type": "application/json" });
    response.end(body);
  } else if (!url.pathname.includes("/graphql/")) {
    response.writeHead(200, { "Content-Type": "text/html; charset=utf-8" });
    response.end(PAGE);
  } else {
    response.writeHead(404);
    response.end();
  }
}).listen(PORT, "127.0.0.1");
