import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { load, plain } from "./vm装载.mjs";

// 哔哩哔哩视频（哔哩哔哩这条线第 03 张）：页面那一层问了才读页面自带的那一份（页面数据.js），插件这一层认地址、等页面换过来、
// 等不到自己要一次、拼收件请求（视频数据.js）。两个脚本装进同一个隔离环境，共用一个假 document。
// 拼出来的 raw 照 app/Tests/Samples/BiliCollect.json（后台的检查照同一份）。放按钮在真浏览器里查。

const samples = JSON.parse(readFileSync(new URL("../../app/Tests/Samples/BiliCollect.json", import.meta.url), "utf8"));

/** 页面上那一份比样例多的东西（用不上的字段、合集里几百集），插件要挑掉 */
function onPage(sample) {
  const video = structuredClone(sample.raw.videoData);
  video.aid = 100 + Number(video.bvid.at(-1));
  video.tid = 17;
  video.stat.now_rank = 3;
  video.owner.extra = "x";
  video.pages = video.pages.map((page) => ({ ...page, weblink: "", from: "vupload" }));
  if (video.ugc_season) video.ugc_season = { ...video.ugc_season, sections: [{ episodes: [{ bvid: "BV1Fake00099" }] }] };
  return { videoData: video, tags: sample.raw.tags.map((tag, index) => ({ ...tag, tag_id: index + 1 })) };
}

/** 一个装好两个脚本的环境；state 是页面的 __INITIAL_STATE__（随时可换），mounted 是那一排网页接管了没有；
 *  covers 是首页那样的封面：true 网页接管了，false 还没有，不写就没有封面 */
function page({ state = null, mounted = true, covers = null } = {}) {
  const listeners = new Map();
  const row = { id: "", parentElement: { id: "arc_toolbar_report", parentElement: { id: "app", __vue__: {}, parentElement: null } } };
  if (mounted) row.parentElement.__vue__ = {};
  const card = covers === null ? null : { parentElement: { id: "app", ...(covers ? { __vue_app__: {} } : {}), parentElement: null } };
  const document = {
    addEventListener: (type, listener) => listeners.set(type, [...(listeners.get(type) || []), listener]),
    removeEventListener: (type, listener) => listeners.set(type, (listeners.get(type) || []).filter((one) => one !== listener)),
    dispatchEvent: (event) => (listeners.get(event.type) || []).forEach((listener) => listener(event)),
    querySelector: (selector) => (selector === ".bili-video-card" ? card : row),
  };
  class CustomEvent {
    constructor(type, options) {
      Object.assign(this, { type, detail: options?.detail });
    }
  }
  const context = load(["通用/协议.js", "平台/哔哩哔哩/页面数据.js", "平台/哔哩哔哩/视频数据.js"],
    { document, CustomEvent, URL, location: { pathname: "/video/BV1Fake00001" }, setTimeout, fetch: () => { throw new Error("不该自己去要"); } });
  context.__INITIAL_STATE__ = state;
  return { context, document, video: context.HimindBiliVideo };
}

/** 假的哔哩哔哩读接口：照路径回；asked 记着要过什么 */
function api(replies) {
  const asked = [];
  const fetcher = async (url, options) => {
    asked.push([url, options?.credentials]);
    const found = Object.entries(replies).find(([path]) => url.includes(path));
    if (!found || found[1] instanceof Error) throw found?.[1] ?? new Error("没有这个接口");
    return { json: async () => found[1] };
  };
  return { asked, fetcher };
}

const FAST = { wait: 30, step: 10 };

test("认地址：视频页的 BV 号、老的 av 号、第几集；番剧、课程、首页、别处不认（防：番剧页也放按钮、第几集记错）", () => {
  const { video } = page();
  const direct = (url) => plain(video.directOf(url));
  assert.deepEqual(direct("https://www.bilibili.com/video/BV1Fake00001/?spm_id_from=333.999"), { bvid: "BV1Fake00001", aid: 0, page: 1 });
  assert.deepEqual(direct("https://www.bilibili.com/video/BV1Fake00002?p=2&t=30"), { bvid: "BV1Fake00002", aid: 0, page: 2 });
  assert.deepEqual(direct("https://www.bilibili.com/video/av170001/"), { bvid: "", aid: 170001, page: 1 });
  for (const url of ["https://www.bilibili.com/bangumi/play/ep1", "https://www.bilibili.com/cheese/play/ep1", "https://www.bilibili.com/",
    "https://www.bilibili.com/video/BV123", "https://www.bilibili.com/opus/900000000000000001"]) {
    assert.equal(video.directOf(url), null, url);
  }
  assert.equal(video.pageUrl("https://www.bilibili.com/video/BV1Fake00002/?p=2&vd_source=abc"), "https://www.bilibili.com/video/BV1Fake00002?p=2");
});

for (const name of ["single", "parts", "season"]) {
  test(`拼包（${name}）：从页面那一份挑出来的 raw 和后台样例一样，多出来的字段、合集里的几百集不带（防：后台收不下、整页数据往上送）`, async () => {
    const sample = samples[name];
    const { video, document } = page({ state: onPage(sample) });
    const data = await video.read(document, sample.root.id, FAST);
    const prepared = video.prepare(data, sample.root.id, "save", sample.page_url, sample.captured_at);
    const payload = plain(prepared.payload);
    // 字幕另要（字幕.js，哔哩哔哩字幕单元测试.mjs）
    const { captions, ...raw } = sample.raw;
    assert.deepEqual(payload.raw, raw);
    assert.deepEqual([payload.source, payload.version, payload.action, payload.root, payload.page_url],
      [sample.source, sample.version, "save", sample.root, sample.page_url]);
    assert.equal(prepared.key, sample.root.id);
    assert.equal(prepared.savedText, `已保存「${sample.raw.videoData.owner.name}」的视频`);
  });
}

test("换了视频页面上还是上一条的：等它换过来，拿到的是眼前这一条（防：存成上一个视频）", async () => {
  const { context, video, document } = page({ state: onPage(samples.single) });
  setTimeout(() => { context.__INITIAL_STATE__ = onPage(samples.parts); }, 15);
  const data = await video.read(document, "BV1Fake00002", { wait: 200, step: 10 });
  assert.equal(data.videoData.bvid, "BV1Fake00002");
});

test("页面上一直是上一条：自己向哔哩哔哩要一次，带着登录状态；标签要不到照样存（防：换过视频以后点保存总说读不到）", async () => {
  const { video, document } = page({ state: onPage(samples.single) });
  const view = { code: 0, data: onPage(samples.parts).videoData };
  const tags = api({ "/web-interface/view?bvid=BV1Fake00002": view, "/tag/archive/tags?bvid=BV1Fake00002": { code: 0, data: [{ tag_name: "木工" }] } });
  const got = await video.read(document, "BV1Fake00002", { ...FAST, fetcher: tags.fetcher });
  assert.equal(got.videoData.bvid, "BV1Fake00002");
  assert.deepEqual(plain(got.tags), [{ tag_name: "木工" }]);
  assert.deepEqual(tags.asked.map((one) => one[1]), ["include", "include"]);
  const lost = api({ "/web-interface/view": view, "/tag/archive/tags": new Error("挂了") });
  assert.deepEqual(plain((await video.read(document, "BV1Fake00002", { ...FAST, fetcher: lost.fetcher })).tags), []);
});

test("封面上存的：页面上没有它，不等、直接要一次；不写在看第几集，地址是这条视频自己的（防：点一张先干等两秒多）", async () => {
  const { video, document } = page({ covers: true });
  const view = { code: 0, data: onPage(samples.parts).videoData };
  const { asked, fetcher } = api({ "/web-interface/view": view, "/tag/archive/tags": { code: 0, data: [] } });
  const data = await video.read(document, "BV1Fake00002", { wait: 0, step: 60000, fetcher });
  assert.equal(asked.length, 2);
  for (const url of ["https://www.bilibili.com/", "https://search.bilibili.com/all?keyword=x", "https://www.bilibili.com/video/BV1Fake00001?p=2"]) {
    const { payload } = plain(video.prepare(data, "BV1Fake00002", "save", url, ""));
    const got = ["page" in payload.raw, payload.page_url, payload.raw.videoData.pages.length];
    assert.deepEqual(got, [false, "https://www.bilibili.com/video/BV1Fake00002", 3], url);
  }
  // 视频动态那一页上存的，交代在哪一页：手机发来的是那条动态，himind 照这个地址认出存好了（哔哩哔哩这条线第 10 张）
  const from = "https://t.bilibili.com/900000000000000004";
  assert.equal(plain(video.prepare(data, "BV1Fake00002", "save", from, "", { from })).payload.page_url, from);
});

test("老的 av 号链接上存的照旧记着第几集（防：编号写法不一样就当成不在看它）", async () => {
  const { video, document } = page({ state: onPage(samples.parts) });
  const data = await video.read(document, "BV1Fake00002", FAST);
  assert.equal(plain(video.prepare(data, "BV1Fake00002", "save", "https://www.bilibili.com/video/av102?p=2", "").payload).raw.page, 2);
  assert.equal("page" in plain(video.prepare(data, "BV1Fake00002", "save", "https://www.bilibili.com/video/av999", "").payload).raw, false);
});

test("页面、接口都拿不到：说清怎么办、不发送（防：拿别的视频顶上、交半截的上去）", async () => {
  const { video, document } = page({ state: onPage(samples.single) });
  for (const reply of [{ code: -404, data: null }, { code: 0, data: onPage(samples.single).videoData }]) {
    const { fetcher } = api({ "/web-interface/view": reply });
    assert.equal(await video.read(document, "BV1Fake00002", { ...FAST, fetcher }), null);
  }
  const offline = api({});
  assert.equal(await video.read(document, "BV1Fake00002", { ...FAST, fetcher: offline.fetcher }), null);
  const prepared = video.prepare(null, "BV1Fake00002", "save", "https://www.bilibili.com/video/BV1Fake00002", "");
  assert.equal(prepared.problem, video.TEXT.missing);
});

test("页面那一层：那一排网页还没接管说没好（最外层 #app 挂着不算）；不要全份时只回编号（防：抢在网页前面插东西、整页错乱；弹幕一动就抄一遍数据）", () => {
  const waiting = page({ state: onPage(samples.single), mounted: false });
  const brief = waiting.video.ask(waiting.document);
  assert.deepEqual([brief.ready, brief.bvid, brief.aid, "videoData" in brief], [false, "BV1Fake00001", 101, false]);
  const ready = page({ state: onPage(samples.single) });
  assert.equal(ready.video.ask(ready.document).ready, true);
  const empty = page();
  assert.deepEqual(plain(empty.video.ask(empty.document, { full: true })).bvid, "");
});

test("页面那一层：封面网页还没接管说没好，接管了、没有封面各是什么（防：首页抢在网页前面往封面里插东西）", () => {
  assert.deepEqual([false, true, null].map((covers) => {
    const { video, document } = page({ covers });
    return video.ask(document).cards;
  }), [false, true, false]);
});
