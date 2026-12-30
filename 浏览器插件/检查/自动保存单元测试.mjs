import assert from "node:assert/strict";
import test from "node:test";
import { collects, flowHarness, ok, prepareOk } from "./保存流程替身.mjs";
import { load, plain } from "./vm装载.mjs";

// 自动保存（公众号这条线第 05 张）：保存流程那一半（通用/保存流程.js 的 autoSave）和插件后台问开关那一半（后台.js）。
// 每条断言后面的话说明它防的是什么问题。

/** 插件后台回的：开关开着（on）、存进去的结果（collect） */
const replies = ({ on = true, collect = () => ok("accepted"), collected = [] } = {}) => (message) => {
  if (message.type === "himind:autoSave") return { on: typeof on === "function" ? on() : on };
  if (message.type === "himind:collect") return collect(message);
  return { kind: "ok", data: { status: "ok", collected_ids: collected } };
};
const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
/** 提示上的按钮：一个、几个、没有，都排成一串 */
const listed = (action) => [].concat(action || []);
const labels = (action) => listed(action).map((one) => one.label);
const pick = (action, label) => listed(action).find((one) => one.label === label);

test("自动保存：开着就存一次，先说「正在保存」再说存好了；同一个标签页刷新不再存", async () => {
  const session = new Map();
  const { flowApi, toasts, sent } = flowHarness({ reply: replies(), session });
  const flow = flowApi.create({ source: "wechat", keyOf: String, prepare: prepareOk });
  const button = flow.makeButton("100");
  await flow.autoSave(button);
  assert.deepEqual(plain(sent.find((message) => message.type === "himind:autoSave")), { type: "himind:autoSave", payload: { source: "wechat", member: "100" } },
    "防止问开关时没说是哪个来源、哪一条（推文要问这一条在不在收件箱里，第 17 张）");
  assert.equal(collects(sent).length, 1, "防止开着自动保存、打开文章不存");
  assert.equal(collects(sent)[0].payload.action, "save");
  assert.deepEqual(toasts, [["正在保存", "waiting"], ["已保存 100", "success"]], "防止自动存的时候页面上没动静，用户不知道它在存");
  assert.equal(button.dataset.state, "saved", "防止存好了按钮还是黑箭头");

  const reloaded = flowHarness({ reply: replies(), session });
  const again = reloaded.flowApi.create({ source: "wechat", keyOf: String, prepare: prepareOk });
  await again.autoSave(again.makeButton("100"));
  assert.equal(collects(reloaded.sent).length, 0, "防止刷新一下又存一遍");
  assert.deepEqual(reloaded.toasts, [], "防止刷新一下又出提示");
  await again.autoSave(again.makeButton("200"));
  assert.equal(collects(reloaded.sent).length, 1, "防止同一个标签页点进另一篇不存（记号要按篇记）");
});

test("自动保存：关着不存、不出提示；按钮照放，点了照常存", async () => {
  const { flowApi, toasts, sent } = flowHarness({ reply: replies({ on: false }) });
  const flow = flowApi.create({ source: "wechat", keyOf: String, prepare: prepareOk });
  const button = flow.makeButton("100");
  await flow.autoSave(button);
  assert.equal(collects(sent).length, 0, "防止关着自动保存也把打开的文章存进去");
  assert.deepEqual(toasts, [], "防止关着也出「正在保存」");
  await button.activate();
  assert.equal(collects(sent).length, 1, "防止关着以后按钮点了不存");

  const stale = flowHarness({ reply: replies(), runtimeId: null });
  const orphan = stale.flowApi.create({ source: "wechat", keyOf: String, prepare: prepareOk });
  await orphan.autoSave(orphan.makeButton("100"));
  assert.deepEqual(stale.toasts, [], "防止插件更新过、旧页面和插件断开了还去存，或一打开就报错");
});

test("自动保存：已经存过的（按钮已经是蓝勾）也照「保存」发，himind 说「此前已保存」，不当成重新抓取", async () => {
  const { flowApi, toasts, sent } = flowHarness({ reply: replies({ collect: () => ok("already_collected"), collected: ["100"] }) });
  const flow = flowApi.create({ source: "wechat", keyOf: String, prepare: prepareOk });
  const button = flow.makeButton("100");
  await wait(250); // 打开时批量问存过没有，问完按钮先变蓝勾
  assert.equal(button.dataset.state, "saved");
  await flow.autoSave(button);
  assert.equal(collects(sent).at(-1).payload.action, "save", "防止存过的一打开就重新抓取一遍，把 himind 里的覆盖掉");
  assert.deepEqual(toasts.at(-1), ["此前已保存", "already"], "防止存过的再打开不知道已经存过");
});

test("自动保存：没存上说原因、带「重试」，点了再存；连不上带「打开 himind」", async () => {
  let fail = true;
  const collect = () => (fail ? { kind: "rejected", error: "himind 未能保存此内容" } : ok("accepted"));
  const { flowApi, toasts, actions, sent } = flowHarness({ reply: replies({ collect }) });
  const flow = flowApi.create({ source: "wechat", keyOf: String, prepare: prepareOk });
  const button = flow.makeButton("100");
  await flow.autoSave(button);
  assert.equal(button.dataset.state, "failed", "防止没存上看起来像存好了");
  assert.deepEqual(toasts.at(-1), ["himind 未能保存此内容", "failure"]);
  assert.equal(actions.at(-1)?.label, "重试", "防止自动存没存上，用户只能刷新页面（刷新也不再自动存）");
  fail = false;
  await actions.at(-1).run();
  assert.equal(collects(sent).length, 2, "防止点了「重试」不存");
  assert.deepEqual(toasts.slice(-2), [["正在保存", "waiting"], ["已保存 100", "success"]]);
  assert.equal(button.dataset.state, "saved");

  const offline = flowHarness({ reply: replies({ collect: () => ({ kind: "connection" }) }) });
  const away = offline.flowApi.create({ source: "wechat", keyOf: String, prepare: prepareOk });
  await away.autoSave(away.makeButton("100"));
  assert.deepEqual(offline.toasts.at(-1), ["无法连接 himind", "failure"]);
  assert.equal(offline.actions.at(-1)?.label, "打开 himind", "防止 himind 没开时只说连不上，用户不知道怎么办");
});

test("自动保存：存好了、存过的、从废纸篓放回的，提示带「在 himind 里看」，点了打开 himind 定位到这一条；himind 没回编号就不放", async () => {
  let reply = { status: "accepted", item_id: 7 };
  const { flowApi, toasts, actions, opened } = flowHarness({ reply: replies({ collect: () => ({ kind: "ok", data: reply }) }) });
  const flow = flowApi.create({ source: "wechat", keyOf: String, prepare: prepareOk });
  await flow.autoSave(flow.makeButton("100"));
  assert.deepEqual(toasts.at(-1), ["已保存 100", "success"]);
  assert.deepEqual(labels(actions.at(-1)), ["在 himind 里看"], "防止自动存好了，想看还得自己去 himind 里找");
  pick(actions.at(-1), "在 himind 里看").run();
  assert.deepEqual(plain(opened), ["himind://open?source=wechat&item=7"], "防止点了只打开 himind、不定位到这一条，或定位到别的一条");
  for (const [status, text] of [["already_collected", "此前已保存"], ["restored", "已从废纸篓放回"]]) {
    reply = { status, item_id: 8 };
    await flow.autoSave(flow.makeButton(status));
    assert.equal(toasts.at(-1)[0], text);
    assert.ok(pick(actions.at(-1), "在 himind 里看"), `防止「${text}」的时候没法一下去 himind 里看`);
  }
  reply = { status: "accepted" };
  await flow.autoSave(flow.makeButton("200"));
  assert.equal(actions.at(-1), null, "防止旧版 himind 没回编号，按钮点了打开一个不存在的编号");
});

test("自动保存：这一回存进来的（新存下、从废纸篓放回）提示带「撤销」，点了请 himind 把这一篇移进废纸篓，按钮变回没存的、别的标签页跟着变", async () => {
  let reply = { status: "accepted", item_id: 7, undo: "token-1" };
  let undone = { kind: "ok", data: { status: "ok" } };
  const reply_ = replies({ collect: () => ({ kind: "ok", data: reply }) });
  const { flowApi, toasts, actions, sent, channels } = flowHarness({ reply: (message) => (message.type === "himind:uncollect" ? undone : reply_(message)) });
  const flow = flowApi.create({ source: "wechat", keyOf: String, prepare: prepareOk });
  const button = flow.makeButton("100");
  await flow.autoSave(button);
  assert.deepEqual(labels(actions.at(-1)), ["在 himind 里看", "撤销"], "防止两个按钮顺序和小样不一样，或者少了「撤销」");
  pick(actions.at(-1), "撤销").run();
  assert.equal(button.dataset.state, "loading", "防止点了「撤销」页面上没动静");
  await wait(0);
  assert.deepEqual(sent.at(-1), { type: "himind:uncollect", payload: { version: 2, source: "wechat", undo: "token-1" } },
    "防止撤销时没带凭证、带错凭证（撤到别的一篇）");
  assert.deepEqual(toasts.at(-1), ["已撤销，移到了 himind 的废纸篓", "success"], "防止撤了不说一声、不说去哪找回来");
  assert.equal(button.dataset.state, "default", "防止撤了按钮还是蓝勾，以为还存着");
  assert.deepEqual(plain(channels[0].posted.at(-1)), { type: "unsaved", ids: ["100", "100"] }, "防止别的标签页同一篇还显示蓝勾");

  const undos = {};
  for (const [status, text, has] of [["restored", "已从废纸篓放回", true], ["already_collected", "此前已保存", false]]) {
    reply = { status, item_id: 8, ...(has ? { undo: "token-2" } : {}) };
    await flow.autoSave(flow.makeButton(status));
    assert.equal(toasts.at(-1)[0], text);
    undos[status] = pick(actions.at(-1), "撤销");
    assert.equal(Boolean(undos[status]), has, has ? "防止从废纸篓放回的撤不了" : "防止此前已保存的也能撤（撤了删掉以前存的）");
  }

  undone = { kind: "rejected", error: "撤销已过期，请在 himind 中将它移到废纸篓" };
  undos.restored.run();
  await wait(0);
  assert.deepEqual(toasts.at(-1), ["撤销已过期，请在 himind 中将它移到废纸篓", "failure"], "防止过期了点撤销没反应，不知道去哪删");
  assert.equal(flow.makeButton("restored").dataset.state, "saved", "防止没撤成按钮却变回没存的");
  undone = { kind: "connection" };
  reply = { status: "accepted", item_id: 9, undo: "token-3" };
  await flow.autoSave(flow.makeButton("300"));
  pick(actions.at(-1), "撤销").run();
  await wait(0);
  assert.deepEqual(toasts.at(-1), ["无法连接 himind，未能撤销", "failure"]);
});

test("自动保存：「这条存过没有」问在撤销以前、回在撤销以后，按钮不再变回蓝勾", async () => {
  // 第 268 张：himind 忙的时候那一句回得慢，提示说移到废纸篓了，按钮却又画成蓝勾
  let answer;
  const late = new Promise((resolve) => { answer = resolve; });
  const reply = replies({ collect: () => ({ kind: "ok", data: { status: "accepted", item_id: 7, undo: "token-1" } }) });
  const { flowApi, actions, sent } = flowHarness({ reply: (message) => (message.type === "himind:collected" ? late : reply(message)) });
  const flow = flowApi.create({ source: "douyin", keyOf: String, prepare: prepareOk });
  const button = flow.makeButton("100"), other = flow.makeButton("200");
  await wait(250);
  assert.ok(sent.some((message) => message.type === "himind:collected"), "这时已经问出去了，还没回");
  await flow.autoSave(button);
  pick(actions.at(-1), "撤销").run();
  await wait(0);
  assert.equal(button.dataset.state, "default");
  answer({ kind: "ok", data: { status: "ok", collected_ids: ["100", "200"] } });
  await wait(0);
  assert.equal(button.dataset.state, "default", "防止撤销了的又画成蓝勾，以为还存着");
  assert.equal(other.dataset.state, "saved", "防止把同一回问的别的几条也丢了");
});

test("自动保存：别的标签页撤销了，这个标签页同一篇也变回没存的", async () => {
  const { flowApi, channels } = flowHarness({ reply: replies({ collected: ["100"] }) });
  const flow = flowApi.create({ source: "wechat", keyOf: String, prepare: prepareOk });
  const button = flow.makeButton("100");
  await wait(250);
  assert.equal(button.dataset.state, "saved");
  channels[0].onmessage({ data: { type: "unsaved", ids: ["100"] } });
  assert.equal(button.dataset.state, "default");
});

test("自动保存：手动点了存好的提示不带「在 himind 里看」（和推文上的一样，小样定的是自动保存那一条）", async () => {
  const { flowApi, actions } = flowHarness({ reply: replies({ on: false, collect: () => ({ kind: "ok", data: { status: "accepted", item_id: 7 } }) }) });
  await flowApi.create({ source: "wechat", keyOf: String, prepare: prepareOk }).makeButton("100").activate();
  assert.equal(actions.at(-1), null, "防止手动点的提示也带「在 himind 里看」「撤销」（只有自动存的带）");
});

test("自动保存：手动点了没存上照旧，提示不带「重试」（红叹号再点就是重试）", async () => {
  const { flowApi, toasts, actions } = flowHarness({ reply: replies({ on: false, collect: () => ({ kind: "rejected", error: "坏了" }) }) });
  const button = flowApi.create({ source: "wechat", keyOf: String, prepare: prepareOk }).makeButton("100");
  await button.activate();
  assert.deepEqual(toasts.at(-1), ["坏了", "failure"]);
  assert.equal(actions.at(-1), null, "防止手动保存的失败提示也多出按钮，和推文上的不一样");
});

/** 装起插件后台（后台.js）：本机 himind 怎么回由 answer 定（返回 null 是连不上），插件自己的存储是 stored */
function background(answer, stored = {}) {
  let listener = null;
  const asked = [];
  // 报到那几样（插件跟着himind走第 02 张，报到单元测试.mjs 管）这里用不着，给个空的
  const idle = { addListener: () => {} };
  const chrome = {
    runtime: { onMessage: { addListener: (fn) => (listener = fn) }, onInstalled: idle, onStartup: idle, getManifest: () => ({ version: "0" }) },
    alarms: { get: async () => ({}), create: async () => {}, onAlarm: idle },
    storage: {
      local: {
        get: async (name) => (name in stored ? { [name]: structuredClone(stored[name]) } : {}),
        set: async (items) => Object.assign(stored, structuredClone(items)),
      },
    },
  };
  const fetch = async (url, init) => {
    asked.push({ url, body: JSON.parse(init.body) });
    const reply = answer(url);
    if (!reply) throw new TypeError("Failed to fetch");
    return { ok: reply.status === 200, json: async () => reply.body };
  };
  const context = { chrome, fetch, Blob, AbortController, setTimeout, clearTimeout };
  context.importScripts = (...files) => load(files, context);
  load(["后台.js"], context);
  const ask = (source, member) => new Promise((resolve) => assert.equal(listener({ type: "himind:autoSave", payload: { source, member } }, {}, resolve), true));
  return { ask, asked, stored };
}

test("公众号：问「存过没有」时带上这一页的地址（平台给的 pageUrl）；推特那样不给的照旧不带", async () => {
  const { flowApi, sent } = flowHarness({ reply: replies({ on: false }) });
  flowApi.create({ source: "wechat", keyOf: String, prepare: prepareOk, pageUrl: () => "https://mp.weixin.qq.com/s/Short1" }).makeButton("100");
  flowApi.create({ source: "x", keyOf: String, prepare: prepareOk }).makeButton("200");
  await wait(250);
  const asked = sent.filter((message) => message.type === "himind:collected").map((message) => message.payload);
  assert.equal(asked.find((one) => one.ids.includes("100"))?.page_url, "https://mp.weixin.qq.com/s/Short1",
    "防止自动保存关着、从手机发来的名单打开存过的那篇，只打勾不再存，名单里那一条一直挂着");
  assert.equal("page_url" in asked.find((one) => one.ids.includes("200")), false);
});

test("插件后台：问 himind 开没开，问到了记下；himind 没开照上回记下的，从没问到过当关着", async () => {
  const stored = {};
  const on = background(() => ({ status: 200, body: { status: "ok", auto_save: { wechat: true } } }), stored);
  assert.deepEqual(plain(await on.ask("wechat")), { on: true }, "防止 himind 开着自动保存，插件却当关着");
  assert.match(on.asked[0].url, /\/v1\/autosave$/, "防止问错了地方（插件和后台的路径对不上）");
  assert.deepEqual(plain(await on.ask("x")), { on: false }, "防止开了公众号的，推特也跟着自动存");

  const away = background(() => null, stored);
  assert.deepEqual(plain(await away.ask("wechat")), { on: true }, "防止 himind 没开时自动保存就不灵了（规格：用上次记下的）");
  const never = background(() => null);
  assert.deepEqual(plain(await never.ask("wechat")), { on: false }, "防止从没问到过就当开着，把看过的文章全存进去");
  const old = background(() => ({ status: 404, body: { status: "rejected", error: "Unknown endpoint" } }));
  assert.deepEqual(plain(await old.ask("wechat")), { on: false }, "防止旧版 himind 没有这个接口时插件出错");

  const off = background(() => ({ status: 200, body: { status: "ok", auto_save: { wechat: false } } }), stored);
  assert.deepEqual(plain(await off.ask("wechat")), { on: false }, "防止 himind 里关掉了，插件还照记下的开着存");
  assert.deepEqual(plain(await background(() => null, stored).ask("wechat")), { on: false }, "防止关掉以后 himind 一退出又照旧的开着存");
});

test("插件后台：推文只存收件箱里等着的那一条，开关开着才存；himind 没开不存（公众号这条线第 17 张）", async () => {
  const stored = {};
  const reply = (waiting, x = true) => () => ({ status: 200, body: { status: "ok", auto_save: { wechat: true, x }, waiting } });
  const listed = background(reply(true), stored);
  assert.deepEqual(plain(await listed.ask("x", "123")), { on: true }, "防止收件箱里的推文开着自动保存，从收件箱打开却不存");
  assert.deepEqual(plain(listed.asked[0].body), { version: listed.asked[0].body.version, source: "x", member: "123" },
    "防止问的时候没带推文编号，himind 说不清它在不在收件箱里");
  assert.deepEqual(plain(await background(reply(false), stored).ask("x", "456")), { on: false }, "防止在 X 上平常浏览的推文也自动存");
  assert.deepEqual(plain(await background(reply(true, false), stored).ask("x", "123")), { on: false }, "防止开关关着也自动存");
  assert.deepEqual(plain(await background(() => null, stored).ask("x", "123")), { on: false },
    "防止 himind 没开时照记下的开关存（存不进去，也说不清它在不在收件箱里）");
  assert.deepEqual(plain(await background(reply(true), stored).ask("wechat", "abc")), { on: true }, "防止问推文的改动把公众号的弄坏");
});

test("插件后台：小红书和公众号各管各的；himind 没开照上回记下的（小红书这条线第 04 张）", async () => {
  const stored = {};
  const reply = (xhs, wechat = false) => () => ({ status: 200, body: { status: "ok", auto_save: { wechat, x: false, xhs } } });
  assert.deepEqual(plain(await background(reply(true), stored).ask("xhs", "6a01")), { on: true }, "防止小红书开着自动保存，插件却当关着");
  assert.deepEqual(plain(await background(() => null, stored).ask("xhs", "6a01")), { on: true }, "防止 himind 没开时小红书自动保存就不灵了");
  assert.deepEqual(plain(await background(() => null, stored).ask("wechat")), { on: false }, "防止开了小红书的，公众号也跟着自动存");
  assert.deepEqual(plain(await background(reply(false, true), stored).ask("xhs", "6a01")), { on: false }, "防止开了公众号的，小红书也跟着自动存");
  const old = background(() => ({ status: 200, body: { status: "ok", auto_save: { wechat: true, x: false } } }));
  assert.deepEqual(plain(await old.ask("xhs", "6a01")), { on: false }, "防止旧版 himind 不写小红书这一项时当成开着");
});

test("插件后台：抖音和小红书各管各的；himind 没开照上回记下的（抖音这条线第 04 张）", async () => {
  const stored = {};
  const reply = (douyin, xhs = false) => () => ({ status: 200, body: { status: "ok", auto_save: { wechat: false, x: false, xhs, douyin } } });
  const video = "7700000000000000005";
  assert.deepEqual(plain(await background(reply(true), stored).ask("douyin", video)), { on: true }, "防止抖音开着自动保存，插件却当关着");
  assert.deepEqual(plain(await background(() => null, stored).ask("douyin", video)), { on: true }, "防止 himind 没开时抖音自动保存就不灵了");
  assert.deepEqual(plain(await background(() => null, stored).ask("xhs", "6a01")), { on: false }, "防止开了抖音的，小红书也跟着自动存");
  assert.deepEqual(plain(await background(reply(false, true), stored).ask("douyin", video)), { on: false }, "防止开了小红书的，抖音也跟着自动存");
  const old = background(() => ({ status: 200, body: { status: "ok", auto_save: { wechat: true, x: false, xhs: true } } }));
  assert.deepEqual(plain(await old.ask("douyin", video)), { on: false }, "防止旧版 himind 不写抖音这一项时当成开着");
});

test("插件后台：Reddit、YouTube、Instagram 和抖音各管各的；himind 没开照上回记下的；旧版 himind 不写算关（各自那条线的第 05、06、06 张）", async () => {
  const stored = {};
  const reply = (switches) => () => ({ status: 200, body: { status: "ok", auto_save: { wechat: false, x: false, xhs: false, douyin: false, ...switches } } });
  const on = async (shell, source, member) => plain(await shell.ask(source, member));
  assert.deepEqual(await on(background(reply({ reddit: true, youtube: false }), stored), "reddit", "1fake06"), { on: true }, "防止 Reddit 开着，插件却当关着");
  assert.deepEqual(await on(background(() => null, stored), "reddit", "1fake06"), { on: true }, "防止 himind 没开时 Reddit 自动保存就不灵了");
  assert.deepEqual(await on(background(() => null, stored), "youtube", "fakeVid0003"), { on: false }, "防止开了 Reddit 的，YouTube 也跟着自动存");
  assert.deepEqual(await on(background(reply({ youtube: true }), stored), "youtube", "fakeVid0003"), { on: true }, "防止 YouTube 开着，插件却当关着");
  assert.deepEqual(await on(background(reply({ douyin: true }), stored), "reddit", "1fake06"), { on: false }, "防止开了抖音的，Reddit 也跟着自动存");
  assert.deepEqual(await on(background(reply({ ins: true }), stored), "ins", "DmadeSer001"), { on: true }, "防止 Instagram 开着，插件却当关着");
  assert.deepEqual(await on(background(reply({ douyin: true }), stored), "ins", "DmadeSer001"), { on: false }, "防止开了抖音的，Instagram 也跟着自动存");
  const old = background(() => ({ status: 200, body: { status: "ok", auto_save: { wechat: true, x: false, xhs: true, douyin: true } } }));
  assert.deepEqual(await on(old, "ins", "DmadeSer001"), { on: false }, "防止旧版 himind 不写 Instagram 这一项时当成开着");
  assert.deepEqual(await on(old, "youtube", "fakeVid0003"), { on: false }, "防止旧版 himind 不写 YouTube 这一项时当成开着");
});
