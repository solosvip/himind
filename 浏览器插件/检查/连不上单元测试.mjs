import assert from "node:assert/strict";
import test from "node:test";
import { plain } from "./vm装载.mjs";
import { collects, flowHarness, ok, prepareOk, until } from "./保存流程替身.mjs";

// himind 连不上时（没开、正在换新版）的保存流程（通用/保存流程.js）：点了保存怎么说、怎么等它起来，「存没存过」没问到怎么再问。
// 每条断言后面的话说明它防的是什么问题。

test("保存流程：himind 没开时提示带「打开 himind」；点了打开 himind，等它起来自动再存一次（待定 33）", async () => {
  let online = false;
  const reply = (message) => {
    if (!online) return { kind: "connection" };
    return message.type === "himind:collect" ? ok("accepted") : ok("ok");
  };
  const { flowApi, toasts, actions, opened, sent } = flowHarness({ reply });
  const flow = flowApi.create({ source: "x", keyOf: String, prepare: prepareOk, reconnect: { every: 5, within: 2000 } });
  const button = flow.makeButton("100");
  await button.activate();
  assert.equal(button.dataset.state, "failed");
  const open = actions.at(-1);
  assert.equal(open?.label, "打开 himind", "防止 himind 没开时只说连不上，用户不知道怎么办");
  const retrying = open.run();
  await new Promise((resolve) => setTimeout(resolve, 20));
  assert.deepEqual(plain(opened), ["himind://open"], "防止点了「打开 himind」没去打开");
  assert.deepEqual(toasts.at(-1), ["正在打开 himind", "waiting"], "防止点了以后没动静，用户以为没点上");
  assert.equal(button.dataset.state, "loading", "防止等 himind 起来时按钮还是红的");
  const before = collects(sent).length;
  online = true;
  await retrying;
  assert.equal(collects(sent).length, before + 1, "防止 himind 起来了还要用户再点一次保存");
  assert.equal(button.dataset.state, "saved");
  assert.deepEqual(toasts.at(-1), ["已保存 100", "success"]);
});

test("保存流程：点了「打开 himind」等不到它起来：停下来再说一回，还能再点", async () => {
  const { flowApi, toasts, actions, opened, sent } = flowHarness({ reply: () => ({ kind: "connection" }) });
  // 等 300 毫秒、每 1 毫秒问一次：只要问过不止一两回。原来只等 30 毫秒，CI 里几路同时跑、机器满时定时器慢，
  // 30 毫秒里只来得及问一两回（2026-12-02 #282 撞到）
  const flow = flowApi.create({ source: "x", keyOf: String, prepare: prepareOk, reconnect: { every: 1, within: 300 } });
  const button = flow.makeButton("100");
  await button.activate();
  await actions.at(-1).run();
  assert.equal(sent.filter((message) => message.type === "himind:collected" && message.payload.ids.includes("100")).length >= 3, true);
  assert.deepEqual(toasts.at(-1), ["仍无法连接 himind", "failure"], "防止一直转圈、一直等");
  assert.equal(button.dataset.state, "failed");
  assert.equal(actions.at(-1)?.label, "打开 himind", "防止等不到以后就没法再试");
  assert.equal(opened.length, 1);
});

test("保存流程：himind 卡住时每回要等一会儿才说没连上：照样按时间停，不按问了几回", async () => {
  const slow = () => new Promise((resolve) => setTimeout(() => resolve({ kind: "connection" }), 40));
  const { flowApi, toasts, actions, sent } = flowHarness({ reply: (message) => (message.type === "himind:collected" ? slow() : { kind: "connection" }) });
  const flow = flowApi.create({ source: "x", keyOf: String, prepare: prepareOk, reconnect: { every: 1, within: 60 } });
  const button = flow.makeButton("100");
  await button.activate();
  const started = Date.now();
  await actions.at(-1).run();
  assert.ok(Date.now() - started < 300, "防止后台卡住时一回回等下去，「正在打开」一挂好几分钟");
  assert.ok(sent.filter((message) => message.type === "himind:collected" && message.payload.ids.includes("100")).length <= 4);
  assert.deepEqual(toasts.at(-1), ["仍无法连接 himind", "failure"]);
});

test("保存流程：打开页面那一刻 himind 正好没连上：过一会儿自己再问，不用切标签页（防：存过的一直显示没存，待定 221）", async () => {
  let online = false;
  const reply = () => (online ? { kind: "ok", data: { status: "ok", collected_ids: ["2"] } } : { kind: "connection" });
  const { flowApi, sent } = flowHarness({ reply });
  const flow = flowApi.create({ source: "x", keyOf: String, prepare: prepareOk, recheck: Array(50).fill(20) });
  const buttons = ["1", "2"].map((id) => flow.makeButton(id));
  const asks = () => sent.filter((message) => message.type === "himind:collected").map((message) => message.payload.ids);
  await until(() => asks().length === 2);
  assert.deepEqual(asks()[1], ["1", "2"], "防：再问时漏了几条");
  online = true;
  await until(() => buttons[1].dataset.state === "saved");
  assert.equal(buttons[0].dataset.state, "default");
});

test("保存流程：himind 一直没开：问几回就停，以后连上了把没问到的都补上（防：没开 himind 的人，每一页都没完没了地问）", async () => {
  let online = false;
  const reply = (message) => (online ? { kind: "ok", data: { status: "ok", collected_ids: message.payload.ids } } : { kind: "connection" });
  const { flowApi, sent } = flowHarness({ reply });
  const flow = flowApi.create({ source: "x", keyOf: String, prepare: prepareOk, recheck: [1, 1, 1] });
  const first = flow.makeButton("1");
  const asks = () => sent.filter((message) => message.type === "himind:collected").length;
  await until(() => asks() === 4);
  await new Promise((resolve) => setTimeout(resolve, 100));
  assert.equal(asks(), 4, "头一回加再问的三回");
  online = true;
  const second = flow.makeButton("2");
  await until(() => second.dataset.state === "saved");
  assert.equal(first.dataset.state, "saved", "防：停下以后连上了，先前那几条还是没存的样子");
});

test("保存流程：正等着再问的时候，回到这个标签页、点存成了一条：马上问，不等满（防：himind 早开了，还要干等一分钟才变蓝勾）", async () => {
  for (const what of ["回到标签页", "存成一条"]) {
    let online = false;
    const reply = (message) => {
      if (!online) return { kind: "connection" };
      return message.type === "himind:collect" ? ok("accepted") : { kind: "ok", data: { status: "ok", collected_ids: ["1"] } };
    };
    const { flowApi, sent, back } = flowHarness({ reply });
    const flow = flowApi.create({ source: "x", keyOf: String, prepare: prepareOk, recheck: [60000] });
    const [first, second] = ["1", "2"].map((id) => flow.makeButton(id));
    await until(() => sent.some((message) => message.type === "himind:collected"));
    await new Promise((resolve) => setTimeout(resolve, 20));
    online = true;
    if (what === "回到标签页") back();
    else await second.activate();
    await until(() => first.dataset.state === "saved");
  }
});
