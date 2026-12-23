// 普通网页的原版从插件交出去（网页这条线第 03 张）：保存流程接着做的那一步（通用/保存流程.js 的 follow）、插件后台打包和交（后台.js 的 sendPage）。
// 真的 Chrome 打包在 网页端到端.sh 里看；这里看那里造不出来的：打不成包、太大、没连上、后台不收。
import assert from "node:assert/strict";
import test from "node:test";
import { load, plain } from "./vm装载.mjs";
import { flowHarness, ok, prepareOk } from "./保存流程替身.mjs";

const { HimindProtocol: protocol } = load(["通用/协议.js"], { URLSearchParams });

/** 点一下按钮：后台收件回 status，接着做的那一步回 lacking（null 是做成了） */
async function pressed(status, lacking) {
  const followed = [];
  const { flowApi, toasts } = flowHarness({
    reply: (message) => (message.type === "himind:collect" ? { kind: "ok", data: { status, item_id: 7 } } : ok("ok")),
  });
  let button = null;
  const follow = async (item) => {
    followed.push([item, button.dataset.state]);
    if (lacking instanceof Error) throw lacking;
    return lacking;
  };
  button = flowApi.create({ source: "web", keyOf: String, prepare: (id, action) => ({ ...prepareOk(id, action), follow }) }).makeButton("100");
  await button.activate();
  return { followed, toasts, state: button.dataset.state };
}

test("正文收下以后接着存原版：带着收件回的编号，这中间一直转圈，都好了才变蓝勾、只出一条提示", async () => {
  const { followed, toasts, state } = await pressed("accepted", null);
  assert.deepEqual(followed, [[7, "loading"]]);
  assert.deepEqual([state, toasts], ["saved", [["已保存 100", "success"]]]);
  assert.deepEqual((await pressed("updated", null)).toasts, [["已重新抓取 100", "success"]]);
});

test("原版没存成：正文已经在了，照样是蓝勾，提示说没存成什么；出了错也不当成没保存", async () => {
  const { toasts, state } = await pressed("accepted", "已保存正文，未保存原版：Chrome 未能打包此网页");
  assert.deepEqual([state, toasts], ["saved", [["已保存正文，未保存原版：Chrome 未能打包此网页", "notLoaded"]]]);
  const broken = await pressed("accepted", new Error("断了"));
  assert.equal(broken.state, "saved");
  assert.equal(broken.toasts.length, 1);
});

test("早就存过的、从废纸篓放回来的不另存原版：原来那份还在", async () => {
  assert.deepEqual((await pressed("already_collected", null)).followed, []);
  assert.deepEqual((await pressed("restored", null)).followed, []);
});

/** 装起插件后台，请它交一页的原版：Chrome 打出来的是 pack（null 是没打成；一串是一回回打出来的，用完了一直是最后一个），本机 himind 照 answer 回（null 是连不上） */
async function sent(pack, answer = { ok: true, status: 200, json: async () => ({ status: "ok" }) }) {
  let listener = null;
  const posted = [];
  const packs = [pack].flat();
  let asked = 0;
  const idle = { addListener: () => {} };
  const onMessage = { addListener: (fn) => (listener = fn) };
  const runtime = { onMessage, onInstalled: idle, onStartup: idle, getManifest: () => ({ version: "0" }), lastError: null };
  const chrome = {
    runtime,
    alarms: { get: async () => ({}), create: async () => {}, onAlarm: idle },
    storage: { local: { get: async () => ({}), set: async () => {} } },
    pageCapture: {
      saveAsMHTML({ tabId }, done) {
        assert.equal(tabId, 5);
        const one = packs[Math.min(asked, packs.length - 1)];
        asked += 1;
        runtime.lastError = one ? null : { message: "Failed" };
        done(one || undefined);
        runtime.lastError = null;
      },
    },
  };
  const context = {
    chrome, AbortController, Blob, URL, URLSearchParams, setTimeout, clearTimeout,
    fetch: async (url, options) => {
      posted.push({ path: url.replace("http://127.0.0.1:17861", ""), type: options.headers["Content-Type"], body: options.body });
      if (!answer) throw new TypeError("Failed to fetch");
      return answer;
    },
  };
  context.importScripts = (...files) => files.forEach((file) => load([file.replace(/^\//, "")], context));
  load(["后台.js"], context);
  posted.length = 0;
  const result = await new Promise((resolve) => {
    listener({ type: "himind:page", payload: { item: 7, width: 1440, height: 900 } }, { tab: { id: 5 } }, resolve);
  });
  return { asked, result: plain(result), posted: posted.filter((one) => one.path.startsWith("/v1/page")) };
}

test("插件后台：把整页打包原样交给本机，地址后面写哪一条、网页多宽多高", async () => {
  const { result, posted } = await sent(new Blob(["打包"]));
  assert.deepEqual(posted.map((one) => one.path), ["/v1/page?item=7&width=1440&height=900"]);
  assert.equal(Buffer.from(posted[0].body).toString(), "打包");
  assert.equal(posted[0].type, "application/octet-stream");
  assert.equal(result.kind, "ok");
});

test("打不成包、太大的：不交，告诉 himind 为什么，回给网页的也说为什么", async () => {
  const none = await sent(null);
  assert.deepEqual(none.posted.map((one) => [one.path, one.body]), [["/v1/page?item=7&problem=not_packed", ""]]);
  assert.deepEqual(none.result, { kind: "problem", problem: "not_packed" });
  const huge = await sent({ size: protocol.MAX_PAGE_BYTES + 1 });
  assert.deepEqual(huge.posted.map((one) => [one.path, one.body]), [["/v1/page?item=7&problem=too_big", ""]]);
  assert.deepEqual(huge.result, { kind: "problem", problem: "too_big" });
});

/** Chrome 158 起的样子：包交出来，里面的临时文件已经删了 */
const gone = { size: 6, arrayBuffer: async () => { throw new DOMException("A requested file or directory could not be found", "NotFoundError"); } };

test("包交出来就读不到了（Chrome 158 起）：重打一个再交；打几回都读不到算没打成，不说成连不上 himind", async () => {
  const again = await sent([gone, gone, new Blob(["打包"])]);
  assert.equal(again.asked, 3);
  assert.deepEqual([again.result.kind, again.posted.length, Buffer.from(again.posted[0].body).toString()], ["ok", 1, "打包"]);
  const never = await sent(gone);
  assert.deepEqual(never.result, { kind: "problem", problem: "not_packed" });
  assert.ok(never.asked < 10, "不能一直打下去");
});

test("himind 没开、himind 不收的说得清", async () => {
  assert.equal((await sent(new Blob(["打包"]), null)).result.kind, "connection");
  const refused = await sent(new Blob(["打包"]), { ok: false, status: 409, json: async () => ({ status: "rejected", error: "页面已切换" }) });
  assert.deepEqual([refused.result.kind, refused.result.error], ["rejected", "页面已切换"]);
});
