import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { load, plain } from "./vm装载.mjs";
import { forwarded } from "./转发页面数据.mjs";

// 哔哩哔哩图文（动态、专栏，哔哩哔哩这条线第 05 张）：认地址、从页面自带的那一份里挑出用得上的、老地址上认这条动态是哪种、
// 页面上没有的向哔哩哔哩要一次、拼收件请求（图文数据.js、页面数据.js）；转发的动态连原动态一起（转发.js，第 11 张）。拼出来的 raw 照 app/Tests/Samples/BiliCollect.json（后台的检查照同一份）。
// 放按钮在真浏览器里查（哔哩哔哩图文端到端.sh）。

const samples = JSON.parse(readFileSync(new URL("../../app/Tests/Samples/BiliCollect.json", import.meta.url), "utf8"));
const COLUMN = samples.column.root.id;
const DYNAMIC = samples.dynamic.root.id;

/** 页面上那一份比样例多的东西：看的人关注没关注、点没点过赞，字的样式，用不上的模块 */
function onPage(name) {
  const { id_str, basic, modules } = structuredClone(samples[name].raw.opus);
  for (const module of modules) {
    if (module.module_author) Object.assign(module.module_author, { following: true, decoration_card: { id: 1 }, avatar: {} });
    for (const one of Object.values(module.module_stat ?? {})) Object.assign(one, { status: true, forbidden: false });
    for (const one of module.module_content?.paragraphs ?? []) {
      one.format = { align: 0 };
      for (const node of one.text?.nodes ?? []) Object.assign(node.word ?? node.rich, { font_size: 17, style: {}, rid: "7" });
    }
  }
  modules.push({ module_type: "MODULE_TYPE_BOTTOM", module_bottom: { share_info: {} } }, { module_type: "MODULE_TYPE_BLOCKED" });
  return { id_str, type: name === "column" ? 1 : 0, basic: { ...basic, rid_str: "1", jump_url: "" }, modules };
}

/** 一个装好脚本的环境：detail 是 opus 页自带的那一份，dynamic 是老地址上画这一条动态的数据，feed 是列表里照先后的一条条，side 是右边那一列网页接管了没有 */
function page({ detail = null, dynamic = null, feed = dynamic ? [dynamic] : [], side = true, pathname = "/" } = {}) {
  const listeners = new Map();
  const shown = {
    ".side-toolbar": { id: "", parentElement: { id: "app", __vue__: {}, parentElement: null }, ...(side ? { __vue__: {} } : {}) },
  };
  const document = {
    addEventListener: (type, listener) => listeners.set(type, [...(listeners.get(type) || []), listener]),
    removeEventListener: (type, listener) => listeners.set(type, (listeners.get(type) || []).filter((one) => one !== listener)),
    dispatchEvent: (event) => (listeners.get(event.type) || []).forEach((listener) => listener(event)),
    querySelector: (selector) => shown[selector] ?? null,
    // 还没画好的那一条没有数据
    querySelectorAll: (selector) => (selector === ".bili-dyn-item" ? feed.map((data) => (data ? { __vue__: { data } } : {})) : []),
  };
  class CustomEvent {
    constructor(type, options) {
      Object.assign(this, { type, detail: options?.detail });
    }
  }
  const files = ["通用/协议.js", "平台/哔哩哔哩/页面数据.js", "平台/哔哩哔哩/视频数据.js", "平台/哔哩哔哩/转发.js",
    "平台/哔哩哔哩/图文数据.js"];
  const context = load(files, { document, CustomEvent, URL, location: { pathname }, setTimeout, fetch: () => { throw new Error("不该自己去要"); } });
  context.__INITIAL_STATE__ = detail ? { detail } : undefined;
  return { document, opus: context.HimindBiliOpus, video: context.HimindBiliVideo };
}

/** 假的读接口：回这一份；asked 记着要过什么 */
function api(reply) {
  const asked = [];
  return { asked, fetcher: async (url, options) => {
    asked.push([url, options?.credentials]);
    if (reply instanceof Error) throw reply;
    return { json: async () => reply };
  } };
}

test("认地址：/opus/ 和动态的老地址；动态首页、视频、专栏首页、别处不认；带的地址不留跟踪参数", () => {
  const { opus } = page();
  const direct = (url) => plain(opus.directOf(url));
  assert.deepEqual(direct(`https://www.bilibili.com/opus/${COLUMN}?spm_id_from=333.999`), { id: COLUMN, old: false });
  assert.deepEqual(direct(`https://t.bilibili.com/${DYNAMIC}/`), { id: DYNAMIC, old: true });
  for (const url of ["https://t.bilibili.com/", "https://www.bilibili.com/video/BV1Fake00001", "https://www.bilibili.com/read/home",
    "https://space.bilibili.com/100000001",
    "https://space.bilibili.com/100000001/dynamic", "https://t.bilibili.com/topic/1",
    "https://www.bilibili.com/opus/", "不是网址"]) assert.equal(opus.directOf(url), null, url);
  assert.equal(opus.pageUrl(`https://www.bilibili.com/opus/${COLUMN}?from=x#reply1`), `https://www.bilibili.com/opus/${COLUMN}`);
  assert.equal(opus.pageUrl(`https://t.bilibili.com/${DYNAMIC}?tab=2`), `https://t.bilibili.com/${DYNAMIC}`);
  assert.equal(opus.pageUrl("https://www.bilibili.com/"), "");
});

for (const [name, word] of [["column", "专栏"], ["dynamic", "动态"]]) {
  test(`拼包（${word}）：挑出来的和后台样例一样，看的人点没点过赞、字的样式、用不上的模块不带；页面自带的不再去要`, async () => {
    const sample = samples[name];
    const { opus, document } = page({ detail: onPage(name) });
    const prepared = opus.prepare(await opus.read(document, sample.root.id), sample.root.id, "save", sample.page_url, sample.captured_at);
    const payload = plain(prepared.payload);
    assert.deepEqual(payload.raw, sample.raw);
    assert.deepEqual([payload.source, payload.version, payload.action, payload.root, payload.page_url],
      [sample.source, sample.version, "save", sample.root, sample.page_url]);
    assert.deepEqual([prepared.key, prepared.savedText, prepared.updatedText], [sample.root.id, `已保存「虚构的观星人」的${word}`, `已重新抓取这条${word}`]);
  });
}

test("评论：专栏、动态各归在哪一处照这一条自带的写法，编号当字认；带上的拼进 raw，没翻到的不写这一格（防：动态的编号十八位，读成数字就找不到它的评论）", () => {
  const { opus } = page();
  const item = (name, type, oid) => ({ ...onPage(name), basic: { comment_type: type, comment_id_str: oid, rid_str: "1" } });
  assert.deepEqual([item("column", 12, "30000003"), item("dynamic", 17, DYNAMIC), null].map((one) => plain(opus.threadOf(one))),
    [{ type: 12, oid: "30000003" }, { type: 17, oid: DYNAMIC }, { oid: "" }]);
  const raw = (given) => plain(opus.prepare(onPage("dynamic"), DYNAMIC, "save", "", "", given)).payload.raw;
  assert.deepEqual(raw({ comments: samples.comments }), { ...samples.dynamic.raw, comments: samples.comments });
  assert.deepEqual([raw({ comments: null }), raw(undefined)], [samples.dynamic.raw, samples.dynamic.raw]);
});

test("老地址上是哪种动态：图文、转发的认自己的编号，视频动态认那条视频，直播不放，还没画出来的先不认", () => {
  const url = `https://t.bilibili.com/${DYNAMIC}`;
  const here = (dynamic) => {
    const { opus, document } = page({ dynamic, pathname: `/${DYNAMIC}` });
    return opus.idHere(document, url);
  };
  const archive = (bvid) => ({ id_str: DYNAMIC, type: "DYNAMIC_TYPE_AV", modules: { module_dynamic: { major: { archive: { bvid } } } } });
  assert.deepEqual(["DRAW", "WORD", "ARTICLE", "FORWARD"].map((kind) => here({ id_str: DYNAMIC, type: `DYNAMIC_TYPE_${kind}` })), Array(4).fill(DYNAMIC));
  assert.equal(here(archive("BV1Fake00001")), "BV1Fake00001");
  const live = { id_str: DYNAMIC, type: "DYNAMIC_TYPE_LIVE_RCMD" };
  assert.deepEqual([archive(""), live, { id_str: "900000000000000099", type: "DYNAMIC_TYPE_DRAW" }, null].map(here),
    ["", "", "", ""]);
  const { opus, document } = page();
  assert.deepEqual([opus.idHere(document, `https://www.bilibili.com/opus/${COLUMN}`), opus.idHere(document, "https://www.bilibili.com/")], [COLUMN, ""]);
});

test("页面上没有的：向哔哩哔哩要一次；列表、引用摊平了的那种写法也留着", async () => {
  const flat = onPage("dynamic");
  const nodes = [{ word: { words: "三脚架", font_size: 17 } }];
  flat.modules.find((one) => one.module_content).module_content.paragraphs = [
    { para_type: 5, list: { style: 2, theme: "dot", items: [{ level: 1, order: 1, order_style: {}, nodes }] } }, { para_type: 4, text: { nodes }, format: {} },
  ];
  const { opus, document } = page();
  const { asked, fetcher } = api({ code: 0, data: { item: flat } });
  const { payload } = plain(opus.prepare(await opus.read(document, DYNAMIC, { fetcher }), DYNAMIC, "save", `https://t.bilibili.com/${DYNAMIC}`, ""));
  assert.deepEqual(asked, [[`https://api.bilibili.com/x/polymer/web-dynamic/v1/opus/detail?id=${DYNAMIC}&features=htmlNewStyle`, "include"]]);
  assert.deepEqual(payload.raw.opus.modules.find((one) => one.module_content).module_content.paragraphs, [
    { para_type: 5, list: { style: 2, items: [{ level: 1, order: 1, nodes: [{ word: { words: "三脚架" } }] }] } },
    { para_type: 4, text: { nodes: [{ word: { words: "三脚架" } }] } },
  ]);
  assert.equal(payload.page_url, `https://t.bilibili.com/${DYNAMIC}`);
});

test("拿不到、拿到的是别的一条：说清怎么办、不发送（防：存成别的一条）", async () => {
  const { opus, document } = page({ detail: onPage("column") });
  for (const reply of [{ code: 0, data: { item: null } }, { code: 0, data: { item: onPage("column") } }, { code: -404 }, new Error("断网")]) {
    assert.equal(await opus.read(document, DYNAMIC, { fetcher: api(reply).fetcher }), null);
  }
  const url = `https://t.bilibili.com/${DYNAMIC}`;
  assert.equal(opus.prepare(null, DYNAMIC, "save", url, "").problem, opus.TEXT.missing);
  assert.equal(opus.prepare({ id_str: DYNAMIC, modules: [] }, DYNAMIC, "save", url, "").problem, opus.TEXT.missing);
});

/** 打开一条转发的动态，点保存以后拼出来的；asked 是向哔哩哔哩要过什么 */
async function forward(shown, reply) {
  const { opus, document } = page({ dynamic: shown, pathname: `/${shown.id_str}` });
  const { asked, fetcher } = api(reply);
  const item = await opus.read(document, shown.id_str, { fetcher });
  return { asked, thread: plain(opus.threadOf(item)), prepared: plain(opus.prepare(item, shown.id_str, "save", `https://t.bilibili.com/${shown.id_str}?tab=2`,
    samples.forward.captured_at)), missing: opus.TEXT.missing };
}

test("转发的动态：转发的话和原动态的全文一起交，和后台样例一样；全文只要一次，看的人点没点过赞不带（防：原动态只存下开头一截）", async () => {
  const { asked, thread, prepared } = await forward(forwarded(samples.forward.raw), { code: 0, data: { item: onPage("dynamic") } });
  assert.deepEqual(prepared.payload.raw, samples.forward.raw);
  assert.deepEqual([prepared.payload.root, prepared.payload.page_url], [samples.forward.root, samples.forward.page_url]);
  assert.deepEqual(asked.map(([url]) => new URL(url).searchParams.get("id")), [DYNAMIC]);
  assert.deepEqual([prepared.savedText, thread], ["已保存「虚构的望远镜店」的动态", { type: 17, oid: samples.forward.root.id }]);
});

test("转发的动态：原动态的全文要不到，说清怎么办、不发送（防：存下半截）", async () => {
  for (const reply of [{ code: -352 }, { code: 0, data: { item: null } }, new Error("断网")]) {
    const { prepared, missing } = await forward(forwarded(samples.forward.raw), reply);
    assert.deepEqual(prepared, { problem: missing });
  }
});

test("转发的动态：原动态是视频的带封面、标题、编号、时长，已经删了的只说一声，都不用另外去要", async () => {
  const video = await forward(forwarded(samples.forwardVideo.raw), new Error("不该去要"));
  assert.deepEqual([video.prepared.payload.raw, video.asked], [samples.forwardVideo.raw, []]);
  const orig = { type: "DYNAMIC_TYPE_NONE" };
  const gone = await forward(forwarded({ ...samples.forward.raw, orig }), new Error("不该去要"));
  assert.deepEqual([gone.prepared.payload.raw, gone.asked], [{ ...samples.forward.raw, orig }, []]);
});

test("转发的动态：原动态是番剧、正在直播的，带封面、标题和它自己那一页，跟踪参数不带；转发时附的图接在话后面", async () => {
  const cardOf = async (type, major) => {
    const shown = forwarded(samples.forwardVideo.raw);
    Object.assign(shown.orig, { type });
    shown.orig.modules.module_dynamic.major = major;
    return (await forward(shown, new Error("不该去要"))).prepared.payload.raw.orig.card;
  };
  const series = { title: "虚构的纪录片：第 3 集", cover: "http://i0.hdslb.com/x.jpg", jump_url: "https://www.bilibili.com/bangumi/play/ep1" };
  assert.deepEqual(await cardOf("DYNAMIC_TYPE_PGC_UNION", { type: "MAJOR_TYPE_PGC", archive: null, pgc: { ...series, stat: {}, epid: "1" } }), series);
  const room = { room_id: 1, title: "编的直播", cover: "https://i0.hdslb.com/y.jpg", link: "//live.bilibili.com/1?live_from=2" };
  const content = JSON.stringify({ type: 1, live_play_info: room });
  assert.deepEqual(await cardOf("DYNAMIC_TYPE_LIVE_RCMD", { type: "MAJOR_TYPE_LIVE_RCMD", live_rcmd: { content } }),
    { title: "编的直播", cover: "https://i0.hdslb.com/y.jpg", jump_url: "//live.bilibili.com/1" });
  assert.equal(await cardOf("DYNAMIC_TYPE_COMMON_SQUARE", { type: "MAJOR_TYPE_BLOCKED", blocked: { hint_message: "编的" } }), undefined);
  const shown = forwarded(samples.forwardVideo.raw);
  const pics = [{ src: "https://i0.hdslb.com/z.jpg", width: 9, height: 8, size: 1 }];
  shown.modules.module_dynamic.desc.rich_text_nodes.push({ type: "RICH_TEXT_NODE_TYPE_VIEW_PICTURE", text: "查看图片", pics });
  const { modules } = (await forward(shown, new Error("不该去要"))).prepared.payload.raw.opus;
  assert.deepEqual(modules.find((one) => one.module_content).module_content.paragraphs[1],
    { para_type: 2, pic: { pics: [{ url: "https://i0.hdslb.com/z.jpg", width: 9, height: 8 }] } });
});

test("动态列表：照先后说清每一条存成什么，视频动态是那条视频，直播、番剧更新、还没画好的不放（防：按钮对到别的一条上）", () => {
  const one = (id_str, type, major = null) => ({ id_str, type, modules: { module_dynamic: { major } } });
  const { document, opus } = page({ feed: [one(DYNAMIC, "DYNAMIC_TYPE_DRAW"), one("900000000000000015", "DYNAMIC_TYPE_LIVE_RCMD"), null,
    one("900000000000000013", "DYNAMIC_TYPE_AV", { archive: { bvid: "BV1Fake00001" } }), one("900000000000000016", "DYNAMIC_TYPE_PGC_UNION"),
    one(COLUMN, "DYNAMIC_TYPE_ARTICLE"), forwarded(samples.forward.raw), one("900000000000000018", "DYNAMIC_TYPE_WORD")] });
  assert.deepEqual(plain(opus.feed(document)), [DYNAMIC, "", "", "BV1Fake00001", "", COLUMN, samples.forward.root.id, "900000000000000018"]);
  assert.deepEqual(plain(page().opus.feed(page().document)), []);
});

test("动态列表里存：专栏交的是要来的全文，网址是它自己那一页；要不到就说打开这条再存、不发送（防：存下列表里那一截）", async () => {
  const shown = { id_str: COLUMN, type: "DYNAMIC_TYPE_ARTICLE", basic: {}, modules: { module_dynamic: { major: { opus: { summary: { text: "开头一截" } } } } } };
  const { document, opus } = page({ feed: [forwarded(samples.forward.raw), shown] });
  const save = async (id, reply) => {
    const { asked, fetcher } = api(reply);
    return { asked, ...plain(opus.prepare(await opus.read(document, id, { fetcher }), id, "save", "https://t.bilibili.com/", "")) };
  };
  const full = await save(COLUMN, { code: 0, data: { item: onPage("column") } });
  assert.deepEqual([full.payload.raw, full.payload.page_url, full.asked.length], [samples.column.raw, `https://www.bilibili.com/opus/${COLUMN}`, 1]);
  assert.equal((await save(COLUMN, { code: -352 })).problem, opus.TEXT.cut);
  const id = samples.forward.root.id;
  const both = await save(id, { code: 0, data: { item: onPage("dynamic") } });
  assert.deepEqual([both.payload.raw, both.payload.page_url], [samples.forward.raw, `https://t.bilibili.com/${id}`]);
});

test("页面那一层：右边那一列网页还没接管说没好；不要全份时不带正文（防：抢在网页前面插东西；页面一动就抄一遍全文）", () => {
  assert.deepEqual([true, false].map((side) => {
    const { video, document } = page({ detail: onPage("column"), side });
    const brief = video.ask(document);
    return [brief.side, "detail" in brief];
  }), [[true, false], [false, false]]);
  const { video, document } = page({ dynamic: forwarded(samples.forward.raw), pathname: `/${samples.forward.root.id}` });
  assert.deepEqual([false, true].map((full) => "item" in video.ask(document, { full }).dynamic), [false, true]);
});
