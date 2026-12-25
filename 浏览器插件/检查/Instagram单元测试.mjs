import assert from "node:assert/strict";
import test from "node:test";
import * as ins from "./仿Instagram数据.mjs";
import { load, plain } from "./vm装载.mjs";

// Instagram 帖子（Instagram这条线第 05 张）：页面那一层在网页自己的请求回来时记下帖子和评论、答问（页面数据.js），插件这一层拼包（帖子数据.js）。
// 几个脚本装进同一个隔离环境，共用假的 document、XMLHttpRequest、fetch。放按钮在真浏览器里查（Instagram端到端.sh）。每条断言后面的话说明它防的是什么问题。

class FakeRequest {
  constructor() {
    this.listeners = [];
    this.responseType = "";
    this.responseText = "";
  }

  open(...opened) {
    this.opened = opened;
  }

  send(body) {
    this.sent = body;
  }

  addEventListener(type, listener) {
    if (type === "load") this.listeners.push(listener);
  }
}

const HOME = "https://www.instagram.com/";

function setup({ page = HOME, scripts = [] } = {}) {
  const document = new EventTarget();
  const written = scripts.map((one) => ({ textContent: typeof one === "string" ? one : JSON.stringify(one) }));
  document.readyState = "complete";
  document.querySelectorAll = () => written;
  const location = { href: page };
  const replies = [];
  const history = { pushState: (_state, _title, url) => { location.href = new URL(url, location.href).href; }, replaceState: () => {} };
  const context = load(["平台/Instagram/认编号.js", "平台/Instagram/页面数据.js", "通用/协议.js", "平台/Instagram/帖子数据.js"], {
    URL, URLSearchParams, FormData, CustomEvent, JSON, document, location, history, XMLHttpRequest: FakeRequest,
    fetch: async () => ({ clone: () => ({ text: async () => replies.shift() }) }),
  });
  const words = (body) => (typeof body === "string" ? body : JSON.stringify(body));
  /** 网页自己发了一个请求、收到这份回话 */
  const respond = (body, variables = {}, url = "/graphql/query") => {
    const request = new context.XMLHttpRequest();
    request.open("POST", url, true);
    request.send(new URLSearchParams({ fb_api_req_friendly_name: "MadeQuery", variables: JSON.stringify(variables) }).toString());
    request.responseText = words(body);
    for (const listener of request.listeners) listener();
    return request;
  };
  const fetched = async (body, options) => {
    replies.push(words(body));
    await context.fetch("https://www.instagram.com/api/graphql", options);
    await new Promise((done) => setTimeout(done, 5));
  };
  const post = context.HimindInsPost;
  return { context, document, location, post, respond, fetched, codeOf: context.HimindInsCode.codeOf, ask: (code) => plain(post.ask(document, code)) };
}

test("认编号：帖子页、短视频页、整屏那一页，前面带不带账号都认；主页、快拍、配乐页不认", () => {
  const { codeOf } = setup();
  const code = ins.seriesCode;
  for (const path of [`/p/${code}/`, `/reel/${code}/?igsh=made`, `/reels/${code}/`, `/tv/${code}`, `/madeup_harbor/p/${code}/`, `/madeup_harbor/reel/${code}/`,
    `/p/${code}/c/1800000001/`]) assert.equal(codeOf(path), code, path);
  for (const path of ["/", "/madeup_harbor/", "/madeup_harbor/reels/", "/reels/", "/reels/audio/123456789/", "/stories/madeup_harbor/123456789/",
    "/explore/", "/p/", "/p/a/"]) assert.equal(codeOf(path), "", path);
});

test("首页往下刷：帖子、推荐来的都记下；快拍不记，广告只知道是广告", () => {
  const { respond, ask, post, document } = setup();
  assert.equal(ask(ins.seriesCode), null, "还没要到的答 null");
  respond(ins.feed);
  assert.equal(ask(ins.seriesCode).media.carousel_media.length, 3, "防：几张里少了");
  assert.equal(ask(ins.photoCode).media.code, ins.photoCode, "防：推荐来的那一种没认出来");
  assert.deepEqual([ins.seriesCode, ins.adCode, ins.storyCode, ins.goneCode].map((code) => post.about(document, code)), ["yes", "ad", "null", "null"]);
  assert.equal(ask(ins.adCode), null, "防：广告也能存");
  respond(ins.one(ins.ad));
  assert.equal(post.about(document, ins.adCode), "yes", "点开作者主页里的同一条，就是一条普通的帖子");
});

test("交出去的只有 himind 要的几样：看的人赞没赞过、存没存过、关没关注作者、统计记号都不带（防：资料里留下账号的痕迹）", () => {
  const { respond, ask } = setup();
  respond(ins.feed);
  respond(ins.comments, { media_id: "7000000000000000010" });
  const data = ask(ins.seriesCode);
  const text = JSON.stringify(data);
  for (const word of ["has_liked", "has_viewer_saved", "friendship_status", "tracking", "has_liked_comment"]) assert.ok(!text.includes(word), word);
  assert.deepEqual(Object.keys(data.media.user).sort(), ["full_name", "id", "pk", "profile_pic_url", "username"]);
  assert.equal(data.media.caption.text, "港口的清晨。\n#海边日落");
  assert.equal(data.media.carousel_media[1].video_versions.length, 3);
  assert.equal(data.comments.length, 2);
});

test("评论归到问的时候写着的那一条；展开的回复挂上它回的那条，同一条不重复；正文不当评论", () => {
  const { respond, ask } = setup();
  respond(ins.feed);
  respond(ins.comments, { media_id: "7000000000000000010" });
  respond(ins.replies, { media_id: "7000000000000000010", parent_comment_id: "11" });
  respond(ins.comments, { media_id: "7000000000000000010" });
  const { comments } = ask(ins.seriesCode);
  assert.deepEqual(comments.map((one) => [one.pk, one.parent_comment_id ?? null]), [["11", null], ["13", null], ["12", "11"]]);
  assert.deepEqual(ask(ins.photoCode).comments, [], "防：评论串到别的帖子上");
});

test("没写是哪条帖子的评论，归到网址上开着的那一条；哪条都没开的不记", () => {
  const { respond, ask, location } = setup();
  respond(ins.feed);
  respond(ins.comments);
  location.href = `${HOME}p/${ins.photoCode}/`;
  assert.deepEqual(ask(ins.photoCode).comments, []);
  respond(ins.comments);
  assert.equal(ask(ins.photoCode).comments.length, 2);
  assert.equal(ask(ins.seriesCode).comments.length, 0);
});

test("回话一行一段、开头带着 for (;;); 的也读得懂；坏的一段不耽误别的；fetch 要来的一样记；别的地址不看", async () => {
  const { respond, fetched, ask } = setup();
  respond(`for (;;);${JSON.stringify(ins.one(ins.single))}\n{坏的 "taken_at"\n${JSON.stringify(ins.one(ins.reel))}`);
  assert.ok(ask(ins.photoCode) && ask(ins.reelCode));
  await fetched(ins.one(ins.series), { method: "POST", body: new URLSearchParams({ variables: "{}" }) });
  assert.ok(ask(ins.seriesCode));
  respond(ins.one(ins.grid), {}, "/ajax/bz");
  assert.equal(ask(ins.gridCode), null);
});

test("写在页面里的第一屏：层数再深也找得到，评论归这一页；后来请求来的更新，不被页面里那份盖回去", () => {
  const { ask, respond } = setup({ page: `${HOME}p/${ins.photoCode}/`, scripts: [ins.embedded(ins.single, ins.comment("21", "写在页面里的")), "{半截 \"taken_at\""] });
  assert.deepEqual(ask(ins.photoCode).comments.map((one) => one.text), ["写在页面里的"]);
  const later = setup({ page: `${HOME}p/${ins.photoCode}/`, scripts: [ins.embedded(ins.single)] });
  later.respond(ins.one({ ...ins.single, like_count: 9999 }));
  assert.equal(later.ask(ins.photoCode).media.like_count, 9999);
  respond(ins.comments, { media_id: "7000000000000000020" });
  assert.equal(ask(ins.photoCode).comments.length, 3, "页面里的和后来要的合在一起");
});

test("网页换网址不重新载入，说一声（防：整屏短视频往下刷，按钮还是上一条的）", () => {
  const { context, document, location } = setup();
  let moved = 0;
  document.addEventListener("himind-ins-moved", () => { moved += 1; });
  context.history.pushState({}, "", `/reels/${ins.reelCode}/`);
  assert.equal(moved, 1);
  assert.equal(location.href, `${HOME}reels/${ins.reelCode}/`);
});

test("拼收件请求：说是帖子，地址分帖子页、短视频页，这一页的地址去掉分享的记号；提示写作者名和是哪种", () => {
  const { post, respond, ask } = setup();
  respond(ins.feed);
  respond(ins.reels);
  const photos = post.prepare(ask(ins.seriesCode), ins.seriesCode, "save", `${HOME}p/${ins.seriesCode}/?igsh=made-up-share`, "2026-12-25T00:00:00Z");
  assert.deepEqual([photos.key, photos.payload.source, photos.payload.root.kind, photos.payload.root.url, photos.payload.page_url],
    [ins.seriesCode, "ins", "post", `${HOME}p/${ins.seriesCode}/`, `${HOME}p/${ins.seriesCode}/`]);
  assert.deepEqual(Object.keys(photos.payload.raw), ["media", "comments"]);
  assert.equal(photos.savedText, "已保存「虚构的港口」的帖子");
  const clip = post.prepare(ask(ins.reelCode), ins.reelCode, "refresh", `${HOME}reels/${ins.reelCode}/`);
  assert.equal(clip.payload.root.url, `${HOME}reel/${ins.reelCode}/`);
  assert.equal(clip.updatedText, "已重新抓取这条短视频");
});

test("打开就存等不等：图和视频齐了、评论到了才算好；写着一条评论都没有的、整屏短视频不等评论（第 06 张；防：一点开就存，评论一条都没有）", () => {
  const { post } = setup();
  const said = [ins.comment("11", "在哪个港口？")];
  assert.equal(post.ready({ media: ins.single, comments: [] }, true), false, "评论还在路上");
  assert.equal(post.ready({ media: ins.single, comments: said }, true), true);
  assert.equal(post.ready({ media: { ...ins.single, comment_count: 0 }, comments: [] }, true), true, "防：没有评论的每回都等满");
  assert.equal(post.ready({ media: ins.reel, comments: [] }, false), true, "整屏短视频的评论不显示出来");
  assert.equal(post.ready({ media: ins.thin, comments: said }, false), false, "只有封面的还不齐");
  assert.equal(post.ready(null, false), false);
});

test("没读到、不齐的不交，说清怎么办：开着的请刷新，格子上的请点开（防：少一张也存下来、不说为什么）", () => {
  const { post } = setup();
  const open = (code) => `${HOME}p/${code}/`;
  const said = (media, code, url) => post.prepare(media && { media, comments: [] }, code, "save", url).problem;
  assert.equal(said(null, ins.goneCode, open(ins.goneCode)), post.TEXT.missing);
  assert.equal(said(null, ins.thinCode, `${HOME}madeup_harbor/`), post.TEXT.closed);
  const lacking = [
    { ...ins.series, carousel_media: ins.series.carousel_media.slice(0, 2) },
    { ...ins.series, carousel_media: undefined },
    { ...ins.series, carousel_media: [ins.series.carousel_media[0], { ...ins.series.carousel_media[1], video_versions: [] }, ins.series.carousel_media[2]] },
    { ...ins.series, carousel_media: [ins.series.carousel_media[0], { ...ins.series.carousel_media[2], image_versions2: null }, ins.series.carousel_media[1]] },
  ];
  for (const media of lacking) assert.equal(said(media, ins.seriesCode, open(ins.seriesCode)), post.TEXT.noMedia);
  assert.equal(said(lacking[0], ins.seriesCode, HOME), post.TEXT.closed);
  assert.equal(said(ins.series, ins.seriesCode, HOME), undefined);
});
