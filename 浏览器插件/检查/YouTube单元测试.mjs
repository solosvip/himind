import assert from "node:assert/strict";
import test from "node:test";
import * as yt from "./仿YouTube数据.mjs";
import { load, plain } from "./vm装载.mjs";

// YouTube 视频（YouTube这条线第 04 张）：页面那一层在 YouTube 自己的请求回来时记下章节、点赞、字幕（评论不存，12-17 用户定），问的时候问播放器要视频那一份，
// 要字幕时让播放器打开一下、要到就关回原样（页面数据.js）；插件这一层认编号、要数据、拼包（视频数据.js）。
// 几个脚本装进同一个隔离环境，共用一个假 document、假 fetch、假 XMLHttpRequest、假 localStorage 和假播放器；
// 放按钮在真浏览器里查。每条断言后面的话说明它防的是什么问题。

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

class FakeStorage {
  constructor(entries = {}) {
    this.map = new Map(Object.entries(entries));
  }

  get length() {
    return this.map.size;
  }

  key(index) {
    return [...this.map.keys()][index] ?? null;
  }

  getItem(key) {
    return this.map.has(key) ? this.map.get(key) : null;
  }

  setItem(key, value) {
    this.map.set(key, String(value));
  }

  removeItem(key) {
    this.map.delete(key);
  }
}

/** 假播放器：换字幕时像真播放器那样用 XMLHttpRequest 去要（fetches 记着要了哪些），也会改 localStorage 里的字幕偏好 */
class FakePlayer {
  constructor(context, response, { track = {}, answers = true } = {}) {
    Object.assign(this, { context, response, track, answers, calls: [], fetches: [] });
  }

  getPlayerResponse() {
    return this.response;
  }

  getOption(module, name) {
    return module === "captions" && name === "track" ? this.track : null;
  }

  loadModule(name) {
    this.calls.push(["load", name]);
  }

  setOption(module, name, value) {
    this.calls.push(["set", plain(value)]);
    this.track = value;
    this.context.localStorage.setItem("yt-player-caption-sticky-language", JSON.stringify({ data: value.languageCode || "" }));
    if (!value.languageCode || !this.answers) return;
    const kind = value.kind === "asr" ? "asr" : "";
    this.fetches.push(`${value.languageCode}|${kind}`);
    setTimeout(() => this.context.respond(yt.timedtext(this.response.videoDetails.videoId, value.languageCode, kind), yt.json3()), 5);
  }
}

function setup({ href = `https://www.youtube.com/watch?v=${yt.videoId}`, initial = yt.next(), prefs = {}, wait } = {}) {
  const players = {};
  const document = new EventTarget();
  document.querySelector = (selector) => players[selector] || null;
  const pending = [];
  const context = {
    URL, CustomEvent, JSON, document, XMLHttpRequest: FakeRequest, location: { href },
    localStorage: new FakeStorage(prefs), ytInitialData: initial, ytInitialPlayerResponse: null,
    setTimeout: (...args) => setTimeout(...args), clearTimeout: (...args) => clearTimeout(...args),
    fetch: (url) => {
      const body = pending.shift();
      return Promise.resolve({ clone: () => ({ text: async () => JSON.stringify(body) }), url });
    },
  };
  load(["平台/YouTube/页面数据.js", "通用/协议.js", "平台/YouTube/视频数据.js"], context);
  /** YouTube 自己用 XMLHttpRequest 要了一份、收到这份回复（播放器要字幕就是这样） */
  context.respond = (url, body) => {
    const request = new context.XMLHttpRequest();
    request.open("GET", url);
    request.responseText = JSON.stringify(body);
    for (const listener of request.listeners) listener();
  };
  /** YouTube 自己用 fetch 要了一份（换视频、往下翻评论） */
  const fetched = async (url, body) => {
    pending.push(body);
    await context.fetch(url);
    await new Promise((resolve) => setTimeout(resolve, 0));
  };
  const addPlayer = (selector, response, options) => (players[selector] = new FakePlayer(context, response, options));
  const ask = async (id, options) => plain(await context.HimindYouTubeVideo.ask(document, id, { ...options, ...(wait ? { wait } : {}) }));
  return { context, video: context.HimindYouTubeVideo, addPlayer, fetched, ask };
}

const NEXT = "https://www.youtube.com/youtubei/v1/next?prettyPrint=false";

test("页面那一层：问的时候交播放器那份视频、第一次打开带的章节（按时间排）、点赞准数、频道头像；往下翻回来的评论不记；页面没有这一条答 null", async () => {
  const { addPlayer, fetched, ask } = setup();
  assert.equal(await ask(yt.videoId), null, "防：播放器还没有这一条时乱答");
  addPlayer("#movie_player", yt.player());
  await fetched(NEXT, yt.commentsPage([yt.comment("Ugc1"), yt.comment("Ugc1.r1", { creator: true })]));
  await fetched(NEXT, yt.commentsPage([yt.comment("Ugc1"), yt.comment("Ugc2", { likes: "" })]));
  const data = await ask(yt.videoId);
  assert.equal(data.videoDetails.title, "Small models for notes", "防：视频那一份没交");
  assert.deepEqual(data.next.chapters, [{ start: 0, title: "Intro" }, { start: 65, title: "Why small" }], "防：章节没记下、没按时间排");
  assert.equal(data.next.likes, 678, "防：点赞数读成按钮上的约数");
  assert.equal(data.next.avatar, "https://yt3.ggpht.com/fake-channel-avatar", "防：频道头像取成小的那张");
  assert.equal(data.comments, undefined, "防：评论不存（用户定的）还在记、还交出去");
  assert.deepEqual(data.size, { width: 1920, height: 1080 }, "防：宽高照嵌入框写成 480×360");
  assert.equal(data.language, "en", "防：原声语言认不出（自动字幕那一条是英语）");
  assert.equal(data.captions, null, "没要字幕就不去要");
});

test("要字幕：挑原声语言的人工字幕、带字幕编号让播放器去要，要到以后关回原来那条，字幕偏好照原样放回", async () => {
  const before = { languageCode: "zh-CN", kind: "", vss_id: ".zh-CN" };
  const { context, addPlayer, ask } = setup({ prefs: { "yt-player-caption-persistence": "{\"data\":\"true\"}" } });
  const player = addPlayer("#movie_player", yt.player(), { track: before });
  const data = await ask(yt.videoId, { captions: true });
  assert.deepEqual(data.captions, { language: "en", kind: "manual", name: "英语", events: yt.json3().events }, "防：字幕没要到、挑错了");
  assert.deepEqual(player.calls[1], ["set", { languageCode: "en", kind: "", vss_id: ".en" }], "防：只说语言，播放器分不清人工和自动");
  assert.deepEqual(player.track, before, "防：要完没关回原来那条字幕");
  assert.deepEqual([...context.localStorage.map.keys()], ["yt-player-caption-persistence"], "防：打开一下字幕把偏好改了没还原");
});

test("播放器之前要过的字幕直接用、不再打开；翻成别的语言显示的那份不算；原来没开字幕的关回没开", async () => {
  const { context, addPlayer, ask } = setup();
  const player = addPlayer("#movie_player", yt.player());
  context.respond(`${yt.timedtext(yt.videoId, "en")}&tlang=zh-Hans`, yt.json3("译过的"));
  context.respond(yt.timedtext(yt.videoId, "en"), yt.json3("Heard before."));
  const data = await ask(yt.videoId, { captions: true });
  assert.equal(data.captions.events[0].segs[0].utf8, "Heard before.", "防：把播放器翻译过的那份当原文");
  assert.equal(player.fetches.length, 0, "防：要过的又让播放器打开一回");

  const other = setup();
  const quiet = other.addPlayer("#movie_player", yt.player());
  await other.ask(yt.videoId, { captions: true });
  assert.deepEqual(plain(quiet.track), {}, "防：原来没开字幕，要完开着");
});

test("挑哪条：没有原声语言的人工字幕用自动字幕；只有别的语言的人工字幕才用它；没有字幕答 null、不碰播放器", async () => {
  const asr = { languageCode: "ja", kind: "asr", vssId: "a.ja", name: { simpleText: "日语 (自动生成)" } };
  const english = { languageCode: "en", kind: "", vssId: ".en", name: { simpleText: "英语" } };
  const one = setup();
  one.addPlayer("#movie_player", yt.player(yt.videoId, { tracks: [english, asr] }));
  assert.deepEqual(plain((await one.ask(yt.videoId, { captions: true })).captions).kind, "auto", "防：日语视频挑了英语翻译字幕当视频里说的话");
  const two = setup();
  two.addPlayer("#movie_player", yt.player(yt.videoId, { tracks: [english] }));
  assert.equal((await two.ask(yt.videoId, { captions: true })).captions.language, "en");
  const three = setup();
  const player = three.addPlayer("#movie_player", yt.player(yt.videoId, { tracks: [] }));
  const data = await three.ask(yt.videoId, { captions: true });
  assert.equal(data.captions, null);
  assert.equal(data.hasCaptions, false, "防：没有字幕的视频说成有");
  assert.equal(player.calls.length, 0, "防：没有字幕还去开字幕");
});

test("Shorts：问 #shorts-player；换视频时 next 按它自己写的视频记", async () => {
  const { context, addPlayer, fetched, ask } = setup({ href: `https://www.youtube.com/shorts/${yt.otherId}`, initial: null });
  addPlayer("#shorts-player", yt.player(yt.otherId));
  await fetched(NEXT, yt.next(yt.videoId));
  const data = await ask(yt.otherId);
  assert.equal(data.videoDetails.videoId, yt.otherId, "防：Shorts 的播放器没认");
  assert.equal(data.next, null, "防：别的视频的章节挂到这一条");
  context.location.href = `https://www.youtube.com/watch?v=${yt.videoId}`;
  assert.equal((await ask(yt.videoId)), null, "这一条播放器里没有：答 null");
});

test("拼包：字段照后台要的样子；不交评论；Shorts 记 shorts、页面地址只留路径", async () => {
  const { context, addPlayer, fetched, ask, video } = setup({ href: `https://www.youtube.com/watch?v=${yt.videoId}&t=30s&list=x` });
  addPlayer("#movie_player", yt.player());
  await fetched(NEXT, yt.commentsPage([yt.comment("Ugc1")]));
  const data = await ask(yt.videoId, { captions: true });
  const ready = plain(video.prepare(data, yt.videoId, "save", context.location.href, "2026-12-17T01:00:00Z"));
  assert.equal(ready.payload.source, "youtube");
  assert.deepEqual(ready.payload.root, { kind: "video", id: yt.videoId, url: `https://www.youtube.com/watch?v=${yt.videoId}` });
  assert.equal(ready.payload.page_url, `https://www.youtube.com/watch?v=${yt.videoId}`, "防：时间、播放列表这些参数带进去");
  const { video: one, comments, captions } = ready.payload.raw;
  assert.deepEqual(one, {
    id: yt.videoId, title: "Small models for notes", description: "How I take notes.\n\nhttps://example.com/notes", channel_id: yt.channelId,
    channel: "Made Up Channel", handle: "made_up_channel", avatar: "https://yt3.ggpht.com/fake-channel-avatar", duration: 754, views: 12345,
    category: "Education", language: "en", thumbnail: `https://i.ytimg.com/vi/${yt.videoId}/maxresdefault.jpg`, width: 1920, height: 1080,
    embeddable: true, shorts: false, chapters: [{ start: 0, title: "Intro" }, { start: 65, title: "Why small" }], has_captions: true,
    published: Date.parse("2026-12-15T12:00:00Z"), likes: 678,
  }, "防：后台要的字段缺了、名字对不上");
  assert.equal(comments, undefined, "防：页面上翻出来的评论交进 himind（用户定了不存）");
  assert.deepEqual(captions, { language: "en", kind: "manual", name: "英语", events: yt.json3().events });
  assert.equal(ready.savedText, "已保存「Made Up Channel」的视频");

  const shorts = setup({ href: `https://www.youtube.com/shorts/${yt.videoId}?feature=share`, initial: null });
  shorts.addPlayer("#shorts-player", yt.player());
  const short = plain(shorts.video.prepare(await shorts.ask(yt.videoId), yt.videoId, "save", shorts.context.location.href));
  assert.equal(short.payload.raw.video.shorts, true, "防：Shorts 没标出来");
  assert.equal(short.payload.page_url, `https://www.youtube.com/shorts/${yt.videoId}`);
});

test("不存：直播中、还没开播、放不了（写原因）、页面没有这一条；有字幕没取到照样存，提示可以重新抓取", async () => {
  const { video } = setup();
  const url = `https://www.youtube.com/watch?v=${yt.videoId}`;
  const base = (player) => ({ videoDetails: player.videoDetails, microformat: player.microformat.playerMicroformatRenderer,
    playability: { status: player.playabilityStatus.status, reason: player.playabilityStatus.reason, embeddable: true }, hasCaptions: true });
  assert.equal(video.prepare(null, yt.videoId, "save", url).problem, video.TEXT.missing);
  assert.equal(video.prepare(base(yt.player(yt.otherId)), yt.videoId, "save", url).problem, video.TEXT.missing, "防：存成了别的视频");
  assert.equal(video.prepare(base(yt.player(yt.videoId, { live: true })), yt.videoId, "save", url).problem, video.TEXT.live);
  const members = video.prepare(base(yt.player(yt.videoId, { status: "LOGIN_REQUIRED", reason: "此视频仅限会员观看" })), yt.videoId, "save", url);
  assert.equal(members.problem, `${video.TEXT.unplayable}：此视频仅限会员观看`, "防：放不了的没说原因");
  const lost = video.prepare(base(yt.player()), yt.videoId, "refresh", url);
  assert.equal(lost.payload.raw.captions, undefined);
  assert.equal(lost.updatedText, `已重新抓取这个视频${video.TEXT.noCaptions}`, "防：字幕没取到不吭声");
});

test("地址认视频页和 Shorts", () => {
  const { video } = setup();
  assert.deepEqual(plain(video.directOf(`https://www.youtube.com/watch?v=${yt.videoId}&t=1`)), { id: yt.videoId, shorts: false });
  assert.deepEqual(plain(video.directOf(`https://www.youtube.com/shorts/${yt.videoId}`)), { id: yt.videoId, shorts: true });
  assert.equal(video.directOf("https://www.youtube.com/@made_up_channel"), null);
  assert.equal(video.directOf("https://www.youtube.com/watch?v=short"), null, "防：编号不对的当成视频");
});
