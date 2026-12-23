import assert from "node:assert/strict";
import test from "node:test";
import * as dy from "./仿抖音数据.mjs";
import { load, plain } from "./vm装载.mjs";

// 抖音作品（抖音这条线第 02 张）：页面那一层在抖音自己的请求回来时记下作品和评论、答问（页面数据.js），插件这一层认编号、要数据、拼包（作品数据.js）。
// 直接打开的图文作品页的作品在网页自带的页面流里（页面流.js，第 06 张），改成列表请求那种写法再交。
// 几个脚本装进同一个隔离环境，共用一个假 document（同一个页面里的事件同步派发，和真浏览器一样）和一个假 XMLHttpRequest；
// 放按钮在真浏览器里查（抖音端到端.sh）。每条断言后面的话说明它防的是什么问题。

class FakeRequest {
  constructor() {
    this.listeners = [];
    this.responseType = "";
    this.responseText = "";
  }

  open(method, url) {
    this.opened = [method, url];
  }

  addEventListener(type, listener) {
    if (type === "load") this.listeners.push(listener);
  }
}

function setup(pace) {
  const context = load(["平台/抖音/页面流.js", "平台/抖音/页面数据.js", "通用/协议.js", "平台/抖音/作品数据.js"], {
    URL, CustomEvent, JSON, document: new EventTarget(), XMLHttpRequest: FakeRequest,
    location: { href: `https://www.douyin.com/video/${dy.videoId}` }, __pace_f: pace,
  });
  /** 抖音自己发了一个请求、收到这份回复 */
  const respond = (url, body) => {
    const request = new context.XMLHttpRequest();
    request.open("GET", url);
    request.responseText = typeof body === "string" ? body : JSON.stringify(body);
    for (const listener of request.listeners) listener();
    return request;
  };
  const ask = (id) => plain(context.HimindDouyinAweme.ask(context.document, id));
  return { aweme: context.HimindDouyinAweme, stream: context.HimindDouyinStream, respond, ask };
}

const DETAIL = (id) => `https://www.douyin.com/aweme/v1/web/aweme/detail/?device_platform=webapp&aweme_id=${id}&a_bogus=x`;
const COMMENTS = (id) => `/aweme/v1/web/comment/list/?aweme_id=${id}&cursor=0&count=5`;
const REPLIES = (id) => `https://www-hj.douyin.com/aweme/v1/web/comment/list/reply/?item_id=${id}&comment_id=c1&cursor=0&count=3`;

test("作品详情回来记下这一条；评论第一页、展开的回复挂上去，评论那一页再来一回，先展开的回复不丢", () => {
  const { respond, ask } = setup();
  assert.equal(ask(dy.videoId), null, "页面还没要到的，答 null");
  respond(DETAIL(dy.videoId), dy.detail(dy.videoId));
  const first = ask(dy.videoId);
  assert.equal(first.aweme.aweme_id, dy.videoId, "防：作品详情没记下");
  assert.equal(first.aweme.video.play_addr.uri, dy.videoUri, "防：视频那一块丢了");
  assert.deepEqual(first.comments, [], "评论还没加载，交空的");
  respond(COMMENTS(dy.videoId), dy.comments());
  respond(REPLIES(dy.videoId), dy.replies());
  respond(COMMENTS(dy.videoId), dy.comments());
  const data = ask(dy.videoId);
  assert.deepEqual(data.comments.map((one) => one.cid), ["c1", "c3"], "防：评论没记下、记重了");
  assert.deepEqual(data.comments[0].reply_comment.map((one) => one.cid), ["c2", "c4"], "防：展开的回复没挂上、或被评论那一页又盖掉");
});

test("推荐往下刷的列表：aweme_list 里的、cards 里写成 JSON 字符串的作品都认；别的作品的评论不混进来", () => {
  const { respond, ask } = setup();
  respond("https://www.douyin.com/aweme/v2/web/module/feed/?module_id=3003101", dy.feed());
  assert.equal(ask(dy.secondId)?.aweme.aweme_id, dy.secondId, "防：列表里的作品没认");
  assert.equal(ask(dy.imagesId)?.aweme.images.length, 2, "防：写成 JSON 字符串的那一种没拆开看");
  respond(COMMENTS(dy.secondId), dy.comments(dy.secondId));
  assert.deepEqual(ask(dy.videoId), null, "防：这一条没要到，却答了别的");
  assert.equal(ask(dy.secondId).comments.length, 2);
});

test("别的接口不看；回的不是 JSON 不出错；抖音自己的请求照常发", () => {
  const { respond, ask } = setup();
  const request = respond("https://www.douyin.com/aweme/v1/web/query/user/", "不是 JSON");
  assert.deepEqual(request.opened, ["GET", "https://www.douyin.com/aweme/v1/web/query/user/"], "防：插件挡了抖音自己的请求");
  respond("https://www.douyin.com/web/api/other/", dy.detail(dy.videoId));
  assert.equal(ask(dy.videoId), null, "防：不是作品接口的也收");
  respond(DETAIL(dy.missingId), dy.detail(dy.missingId));
  assert.equal(ask(dy.missingId), null, "被删的回 null，不记");
  assert.equal(ask("不是编号"), null);
});

test("只记最近的 200 条：推荐一直往下刷，早的丢掉、眼前的在", () => {
  const { respond, ask } = setup();
  const list = Array.from({ length: 230 }, (_, n) => ({ ...dy.aweme(dy.secondId), aweme_id: String(7800000000000000000n + BigInt(n)) }));
  respond("/aweme/v2/web/module/feed/", { aweme_list: list });
  assert.equal(ask(list[0].aweme_id), null, "防：一直往下刷，记的越来越多");
  assert.equal(ask(list.at(-1).aweme_id)?.aweme.aweme_id, list.at(-1).aweme_id);
});

test("认直接打开的作品页（视频、图文）地址里的编号；别的页面不认；带上的这一页地址只留路径和点开的那一条", () => {
  const { aweme } = setup();
  assert.deepEqual(plain(aweme.directOf(`https://www.douyin.com/video/${dy.videoId}?previous_page=web_code_link`)), { id: dy.videoId, kind: "video" });
  assert.deepEqual(plain(aweme.directOf(`https://www.douyin.com/note/${dy.noteId}`)), { id: dy.noteId, kind: "note" }, "防：图文页不认，按钮放不上");
  for (const url of [`https://www.douyin.com/jingxuan?modal_id=${dy.videoId}`, "https://www.douyin.com/?recommend=1",
    `https://www.douyin.com/user/${dy.secUid}`, "https://www.douyin.com/note/不是编号", "不是地址"]) {
    assert.equal(aweme.directOf(url), null, url);
  }
  assert.equal(aweme.pageUrl(`https://www.douyin.com/jingxuan?modal_id=${dy.videoId}&from=1`), `https://www.douyin.com/jingxuan?modal_id=${dy.videoId}`);
  assert.equal(aweme.pageUrl(`https://www.douyin.com/video/${dy.videoId}?previous_page=x`), `https://www.douyin.com/video/${dy.videoId}`);
});

test("拼包：视频交页面拿到的 { aweme, comments } 原样；没视频、没读到的说清原因、不交", () => {
  const { aweme, respond, ask } = setup();
  respond(DETAIL(dy.videoId), dy.detail(dy.videoId));
  respond(COMMENTS(dy.videoId), dy.comments());
  const ready = aweme.prepare(ask(dy.videoId), dy.videoId, "save", `https://www.douyin.com/video/${dy.videoId}?from=x`, "2026-12-17T01:00:00Z");
  const sent = plain(ready.payload);
  assert.equal(sent.source, "douyin");
  assert.deepEqual(sent.root, { kind: "video", id: dy.videoId, url: `https://www.douyin.com/video/${dy.videoId}` }, "防：后台认不出是哪一条");
  assert.equal(sent.page_url, `https://www.douyin.com/video/${dy.videoId}`);
  assert.equal(sent.raw.aweme.desc, dy.aweme(dy.videoId).desc, "防：交上去的不是原样");
  assert.equal(sent.raw.comments[0].reply_comment[0].cid, "c2", "防：评论、回复没跟着交");
  assert.equal(ready.savedText, "已保存「虚构的博主」的视频");
  assert.equal(ready.updatedText, "已重新抓取这条视频");
  assert.equal(aweme.prepare(null, dy.videoId, "save", "").problem, aweme.TEXT.missing, "防：没读到的也交");
  assert.equal(aweme.prepare(ask(dy.videoId), dy.secondId, "save", "").problem, aweme.TEXT.missing, "防：交了别的那一条");
  const silent = { aweme: { ...dy.aweme(dy.videoId), video: { play_addr: { url_list: [] } } }, comments: [] };
  assert.equal(aweme.prepare(silent, dy.videoId, "save", "").problem, aweme.TEXT.noVideo, "防：没有视频的也交");
});

test("拼包：图文作品（列表里的）说 note、原文是 /note/ 那一页，提示写「图文」；有图读不出地址的说清原因、不交", () => {
  const { aweme, respond, ask } = setup();
  respond("/aweme/v2/web/module/feed/", dy.feed());
  const ready = aweme.prepare(ask(dy.imagesId), dy.imagesId, "save", `https://www.douyin.com/?recommend=1`, "2026-12-17T01:00:00Z");
  const sent = plain(ready.payload);
  assert.deepEqual(sent.root, { kind: "note", id: dy.imagesId, url: `https://www.douyin.com/note/${dy.imagesId}` }, "防：图文作品当视频交，后台拒收");
  assert.deepEqual(sent.raw.aweme.images.map((one) => one.url_list[0]), [dy.photo(1), dy.photo(2)], "防：图没跟着交");
  assert.equal(ready.savedText, "已保存「虚构的博主」的图文");
  assert.equal(ready.updatedText, "已重新抓取这条图文");
  const broken = { aweme: { ...dy.aweme(dy.imagesId), images: [{ url_list: [] }] }, comments: [] };
  assert.equal(aweme.prepare(broken, dy.imagesId, "save", "").problem, aweme.TEXT.noImages, "防：图没读到也交，存成缺图的一条");
});

test("直接打开的图文页：请求里没有这一条，去页面流里找，改成列表请求那种写法（下划线、author、statistics）再交", () => {
  const { aweme, stream, respond, ask } = setup(dy.stream(dy.noteId));
  const data = ask(dy.noteId);
  const want = dy.aweme(dy.noteId);
  assert.equal(data?.aweme.aweme_id, dy.noteId, "防：页面流里的那一条没找到，点了说没读到");
  assert.deepEqual(data.aweme.author, want.author, "防：作者没改回 author（后台读不到作者，拒收）");
  assert.deepEqual(data.aweme.statistics, want.statistics, "防：点赞数这些没改回 statistics");
  assert.deepEqual(data.aweme.images, want.images, "防：图的地址没改回 url_list");
  assert.deepEqual(data.aweme.text_extra, want.text_extra, "防：话题没改回来");
  assert.equal(data.aweme.item_title, "虚构的周末书店");
  assert.equal(data.aweme.create_time, want.create_time);
  assert.ok(!("log_pb" in data.aweme) && !("raw_ad_data" in data.aweme), "防：页面流里写成 $undefined 的当成字交上去");
  assert.deepEqual(data.comments, [], "评论还没加载，交空的");
  const ready = aweme.prepare(data, dy.noteId, "save", `https://www.douyin.com/note/${dy.noteId}`, "2026-12-17T01:00:00Z");
  assert.equal(plain(ready.payload).root.kind, "note");
  assert.equal(ask(dy.videoId), null, "防：页面流里没有的一条也答了别的");
  assert.equal(stream.read(dy.stream(dy.noteId), dy.imagesId), null, "页面流里没有这一条，答 null");
  assert.equal(stream.read(null, dy.noteId), null, "没有页面流（视频页、推荐页），答 null");
  assert.equal(stream.read([[1, `7:{"awemeId":"${dy.noteId}"`]], dy.noteId), null, "防：读不懂的一行出错");
  respond(DETAIL(dy.videoId), dy.detail(dy.videoId));
  assert.equal(ask(dy.videoId)?.aweme.aweme_id, dy.videoId, "请求里有的照旧从请求里答");
});
