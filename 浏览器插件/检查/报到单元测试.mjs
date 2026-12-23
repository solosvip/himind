import assert from "node:assert/strict";
import test from "node:test";
import { load, plain } from "./vm装载.mjs";

// 插件报到、自己更新（插件跟着himind走第 02、03 张）：插件后台（后台.js 开起 报到.js）在装上、Chrome 启动、之后每两分钟
// 向 himind 说一声自己在、是哪一版；himind 带的那份比自己新就重新加载，同一版只试一次。
// 每条断言后面的话说明它防的是什么问题。

const tick = () => new Promise((resolve) => setTimeout(resolve, 0));

/**
 * 装起插件后台：chrome 的几样换成记下来的替身。
 * own 是插件自己的版本；offered 是 himind 回话里带的那份（null 不带）；online 是本机 himind 开没开；
 * alarms 是已经排着的定时；stored 是插件自己存储里原有的
 */
function background({ own = "0.4.6", offered = own, online = true, alarms = {}, stored = {} } = {}) {
  const asked = [];
  const listeners = { installed: [], startup: [], alarm: [] };
  const created = [];
  const reloads = [];
  const storage = { ...stored };
  const chrome = {
    runtime: {
      getManifest: () => ({ version: own }),
      onMessage: { addListener: () => {} },
      onInstalled: { addListener: (fn) => listeners.installed.push(fn) },
      onStartup: { addListener: (fn) => listeners.startup.push(fn) },
      reload: () => reloads.push({ ...storage }),
    },
    alarms: {
      get: async (name) => alarms[name],
      create: async (name, info) => {
        created.push({ name, ...info });
        alarms[name] = { name, ...info };
      },
      onAlarm: { addListener: (fn) => listeners.alarm.push(fn) },
    },
    storage: {
      local: {
        get: async (key) => (key in storage ? { [key]: storage[key] } : {}),
        set: async (values) => Object.assign(storage, values),
      },
    },
  };
  const fetch = async (url, init) => {
    asked.push({ url, body: JSON.parse(init.body) });
    if (!online) throw new TypeError("Failed to fetch");
    return { ok: true, json: async () => ({ status: "ok", ...(offered === null ? {} : { plugin: offered }) }) };
  };
  const context = { chrome, fetch, Blob, AbortController, setTimeout, clearTimeout };
  context.importScripts = (...files) => load(files, context);
  load(["后台.js"], context);
  const hellos = () => asked.filter((one) => one.url.endsWith("/v1/hello"));
  const fire = async (kind) => {
    const event = { installed: [{ reason: "install" }], startup: [], alarm: [{ name: "himind-hello" }] }[kind];
    listeners[kind].forEach((fn) => fn(...event));
    for (let i = 0; i < 5; i += 1) await tick();
  };
  return { listeners, created, hellos, alarms, reloads, storage, fire, compare: context.HimindHello.compareVersions };
}

test("报到：装上、Chrome 启动、每两分钟那一下都报，说的是 manifest 里的版本", async () => {
  const { listeners, hellos, fire } = background({ own: "0.4.5" });
  await tick();
  assert.equal(hellos().length, 0, "防：后台每回醒来都报一次（看推特时一直在醒），白白多发");

  await fire("installed");
  assert.equal(hellos().length, 1, "防：装上插件不报到，没看推特之前 himind 一直写没连上");
  assert.deepEqual(plain(hellos()[0]), { url: "http://127.0.0.1:17861/v1/hello", body: { version: 2, plugin: "0.4.5" } },
    "防：报到时不说自己是哪一版，设置页写不出插件版本、以后没法自己更新");

  await fire("startup");
  assert.equal(hellos().length, 2, "防：Chrome 重新打开以后不报到，himind 要等用户看推特才知道插件在");

  await fire("alarm");
  assert.equal(hellos().length, 3, "防：开着 Chrome 一整天，himind 过五分钟就写插件没连上");
  listeners.alarm.forEach((fn) => fn({ name: "别的定时" }));
  await tick();
  assert.equal(hellos().length, 3, "防：别的定时响了也报到");
});

test("报到的定时：每两分钟一次；已经排着就不重排", async () => {
  const fresh = background();
  await tick();
  assert.deepEqual(plain(fresh.created), [{ name: "himind-hello", periodInMinutes: 2 }], "防：没排定时，装上以后只报一回");

  const running = background({ alarms: { "himind-hello": { name: "himind-hello", periodInMinutes: 2 } } });
  await tick();
  assert.deepEqual(running.created, [], "防：后台每回醒来都重排，计时一直往后推、一直不响");
});

test("himind 没开：报到连不上，不报错、不弄坏插件后台、不重新加载", async () => {
  const { hellos, reloads, fire } = background({ online: false });
  await fire("installed");
  await fire("alarm");
  assert.equal(hellos().length, 2, "防：连不上一回以后就不再报了");
  assert.equal(reloads.length, 0);
});

test("自己更新：himind 带的那份比自己新就重新加载，先记下为了哪一版", async () => {
  const plugin = background({ own: "0.4.6", offered: "0.4.10" });
  await plugin.fire("alarm");
  assert.equal(plugin.reloads.length, 1, "防：himind 升级了，Chrome 里一直跑旧插件，要用户自己去点「重新加载」");
  assert.deepEqual(plugin.reloads[0], { reloadedFor: "0.4.10" }, "防：重新加载前没记下，读到的还旧就一直重新加载");
  assert.equal(plugin.hellos()[0].body.stuck, undefined, "防：还没试过就说更新不了");
});

test("自己更新：一样、更旧、回话里没带、带的写法不对，都不动", async () => {
  for (const offered of ["0.4.6", "0.4.5", "0.3.99", null, "", "0.4.7-beta", "v0.4.7", "0.4.7.0.1", 7]) {
    const plugin = background({ own: "0.4.6", offered });
    await plugin.fire("installed");
    assert.equal(plugin.reloads.length, 0, `防：照「${offered}」白白重新加载，开着的页面上的按钮全都断开`);
  }
});

test("同一版只试一次：重新加载以后还旧，报到说 stuck、不再试；himind 又带了更新的再试一次", async () => {
  // 重新加载完：插件是从别的文件夹装的，读到的还是 0.4.6
  const stuck = background({ own: "0.4.6", offered: "0.4.10", stored: { reloadedFor: "0.4.10" } });
  await stuck.fire("installed");
  await stuck.fire("alarm");
  assert.equal(stuck.reloads.length, 0, "防：插件不是从 himind 的文件夹装的，每两分钟重新加载一回，页面上的按钮一直断");
  assert.equal(stuck.hellos()[0].body.stuck, true, "防：更新不了，himind 设置页不知道、不叫用户重新安装");

  const newer = background({ own: "0.4.6", offered: "0.4.11", stored: { reloadedFor: "0.4.10" } });
  await newer.fire("alarm");
  assert.deepEqual(newer.reloads, [{ reloadedFor: "0.4.11" }], "防：试过一版以后再也不试，重新安装好了也不跟着 himind 更新");

  const updated = background({ own: "0.4.10", offered: "0.4.10", stored: { reloadedFor: "0.4.10" } });
  await updated.fire("installed");
  assert.equal(updated.hellos()[0].body.stuck, undefined, "防：已经更新好了，设置页还叫用户重新安装");
});

test("几处同时报到（装上和定时一起响）：只重新加载一次", async () => {
  const plugin = background({ own: "0.4.6", offered: "0.4.10" });
  plugin.listeners.installed.forEach((fn) => fn({ reason: "install" }));
  plugin.listeners.startup.forEach((fn) => fn());
  plugin.listeners.alarm.forEach((fn) => fn({ name: "himind-hello" }));
  for (let i = 0; i < 5; i += 1) await tick();
  assert.equal(plugin.reloads.length, 1, "防：一下重新加载好几回");
});

test("比版本：按段比数字，和 Chrome 一样", () => {
  const { compare } = background();
  assert.ok(compare("0.4.10", "0.4.9") > 0, "防：按字比，0.4.10 被当成比 0.4.9 旧，新版不更新");
  assert.ok(compare("1", "0.9.9") > 0);
  assert.equal(compare("0.4", "0.4.0"), 0);
  assert.ok(compare("0.4.5", "0.4.6") < 0);
});
