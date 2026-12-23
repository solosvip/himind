// 会动的网页的源代码从插件交出去（网页这条线第 09 张，源代码.js）：取哪些、不取哪些、谁去取、拼成什么样。
// 真的 Chrome 里取一遍在 网页端到端.sh 里看。
import assert from "node:assert/strict";
import test from "node:test";
import { load } from "./vm装载.mjs";

const HOME = "https://a.com/play/";

/** 装起 源代码.js，照 page 那一页取一遍：files 是网址 → 内容（没写的取不到），resources 是浏览器取过的 [网址, 哪样] */
async function sent({ files, resources = [], at = HOME, words = 12, limit = null }) {
  const asked = [];
  let inside = false;
  const context = load(["通用/协议.js"], {
    URL, URLSearchParams, TextEncoder, DataView, Blob, AbortSignal, Uint8Array, atob, btoa, Date,
    location: { href: at },
    performance: { getEntriesByType: () => resources.map(([name, initiatorType]) => ({ name, initiatorType })) },
    document: { body: { innerText: "字".repeat(words) }, images: [], querySelectorAll: () => [] },
    fetch: async (url, options) => {
      asked.push({ url, inside, credentials: options.credentials ?? "same-origin", cache: options.cache });
      const text = files[url];
      if (text === undefined) return { ok: false, headers: new Headers() };
      const bytes = new TextEncoder().encode(text);
      return { ok: true, headers: new Headers({ "content-type": "text/plain" }), arrayBuffer: async () => bytes.buffer };
    },
    chrome: {
      scripting: {
        executeScript: async ({ target, func, args }) => {
          assert.deepEqual([target.tabId, [...target.frameIds]], [3, [5]]);
          inside = true;
          // 放进网页里跑的：开头那一下就发出去了，之后的事和谁在取无关
          const running = func(...args);
          inside = false;
          return [{ result: await running }];
        },
      },
    },
  });
  if (limit) context.HimindProtocol = { ...context.HimindProtocol, ...limit };
  load(["源代码.js"], context);
  const posted = [];
  await context.HimindWebSource.send(3, 5, 7, async (path, body, type) => posted.push({ path, body, type }));
  return { asked, posted, pack: posted[0] && unpack(Buffer.from(await posted[0].body.arrayBuffer())) };
}

/** 照后台 LivePack 的拆法拆开 */
function unpack(data) {
  const length = data.readUInt32BE(0);
  const head = JSON.parse(data.subarray(4, 4 + length).toString());
  let next = 4 + length;
  const files = Object.fromEntries(head.files.map(({ url, size }) => [url, data.subarray(next, (next += size)).toString()]));
  assert.equal(next, data.length, "后面多出一截");
  return { at: head.at, words: head.words, files };
}

test("取网页自己、脚本、样式、图，拼成一份交给后台：地址、字数、每个文件的内容都对（防：拼错一位，后台拆不开）", async () => {
  const files = { [HOME]: "<p>网页</p>", "https://a.com/play/a.js": "动()", "https://a.com/图.png": "图", "https://cdn.com/b.css": "p{}" };
  const { posted, pack } = await sent({
    files, at: `${HOME}#第二节`, resources: [["https://a.com/图.png", "img"], ["https://a.com/play/a.js", "script"], ["https://cdn.com/b.css", "link"]],
  });
  assert.deepEqual([posted.length, posted[0].path, posted[0].type], [1, "/v1/live?item=7", "application/octet-stream"]);
  assert.deepEqual(pack, { at: HOME, words: 12, files });
});

test("网页向网站要数据的不重新请求，明摆着是文件的才取（防：替用户在网站上又做了一回）", async () => {
  const { asked } = await sent({
    files: { [HOME]: "页" },
    resources: [
      ["https://a.com/api/like?id=1", "fetch"], ["https://a.com/api/list", "xmlhttprequest"], ["https://a.com/log.json", "beacon"],
      ["https://a.com/map.json?v=2", "fetch"], ["https://a.com/engine.wasm", "fetch"], ["data:image/png;base64,AA", "img"], ["blob:https://a.com/1", "script"],
    ],
  });
  assert.deepEqual(asked.map((one) => one.url).sort(), ["https://a.com/engine.wasm", "https://a.com/map.json?v=2", HOME]);
});

test("同网站的在网页里取，别的网站的由插件后台取、不带登录，都先用浏览器存着的（防：带着用户的登录去要别的网站）", async () => {
  const files = { [HOME]: "页", "https://a.com/a.js": "一", "https://cdn.com/b.js": "二" };
  const { asked } = await sent({ files, resources: [["https://a.com/a.js", "script"], ["https://cdn.com/b.js", "script"]] });
  const by = Object.fromEntries(asked.map(({ url, inside, credentials, cache }) => [url, [inside, credentials, cache]]));
  assert.deepEqual(by, {
    [HOME]: [true, "same-origin", "force-cache"],
    "https://a.com/a.js": [true, "same-origin", "force-cache"],
    "https://cdn.com/b.js": [false, "omit", "force-cache"],
  });
});

test("网页自己没取到、地址不是网站上的：不交（防：交一份打不开的，himind 白试一回）", async () => {
  const lost = await sent({ files: { "https://a.com/a.js": "一" }, resources: [["https://a.com/a.js", "script"]] });
  assert.deepEqual([lost.posted.length, lost.asked.map((one) => one.url)], [0, [HOME]]);
  assert.equal((await sent({ files: {}, at: "about:srcdoc" })).posted.length, 0);
});

test("放不下的先舍声音和视频，不超上限（防：一段大视频把整份挤得交不出去）", async () => {
  const spare = 1024 * 1024;
  const files = { [HOME]: "页", "https://a.com/片.mp4": "很长很长的视频", "https://a.com/a.js": "一二" };
  const resources = [["https://a.com/片.mp4", "video"], ["https://a.com/a.js", "script"]];
  const { pack } = await sent({ files, resources, limit: { MAX_PAGE_BYTES: spare + 12 } });
  assert.deepEqual(Object.keys(pack.files), [HOME, "https://a.com/a.js"]);
  // 几个一起取的时候，单看都放得下、加起来超了
  const both = { [HOME]: "页", "https://a.com/a.js": "一二", "https://a.com/b.js": "三四" };
  const scripts = [["https://a.com/a.js", "script"], ["https://a.com/b.js", "script"]];
  const tight = await sent({ files: both, resources: scripts, limit: { MAX_PAGE_BYTES: spare + 12 } });
  assert.deepEqual(Object.keys(tight.pack.files), [HOME, "https://a.com/a.js"]);
  const few = await sent({ files, resources, limit: { MAX_LIVE_FILES: 2 } });
  assert.deepEqual(Object.keys(few.pack.files), [HOME, "https://a.com/a.js"]);
});

/** 装起整个插件后台，交一页的原版：himind 照 answer 回（null 是连不上）；回先后做了什么 */
async function saved({ frame = null, answer = { ok: true, status: 200, json: async () => ({ status: "ok" }) } } = {}) {
  const steps = [];
  let listener = null;
  const idle = { addListener: () => {} };
  const context = {
    AbortController, Blob, URL, URLSearchParams, setTimeout, clearTimeout,
    fetch: async (url) => {
      if (!answer) throw new TypeError("Failed to fetch");
      steps.push(new URL(url).pathname);
      return answer;
    },
    chrome: {
      runtime: {
        onMessage: { addListener: (fn) => (listener = fn) }, onInstalled: idle, onStartup: idle, getManifest: () => ({ version: "0" }), lastError: null,
      },
      alarms: { get: async () => ({}), create: async () => {}, onAlarm: idle },
      storage: { local: { get: async () => ({}), set: async () => {} } },
      pageCapture: { saveAsMHTML: (_, done) => done(new Blob(["打包"])) },
      scripting: {
        executeScript: async () => [
          { frameId: 0, result: { href: HOME, width: 1440, height: 900 } }, { frameId: 5, result: { href: "https://in.com/x", width: 1200, height: 800 } },
        ],
      },
    },
  };
  context.importScripts = (...files) => files.forEach((file) => load([file], context));
  load(["后台.js"], context);
  await new Promise((resolve) => setTimeout(resolve, 0));
  steps.length = 0;
  context.HimindWebSource = { send: async (tab, frameId, item) => steps.push(`取第 ${item} 条 标签页 ${tab} 框 ${frameId}`) };
  await new Promise((resolve) => {
    const payload = { item: 7, width: 1440, height: 900, ...(frame && { frame }) };
    listener({ type: "himind:page", payload }, { tab: { id: 3 } }, (result) => resolve(steps.push(`回话 ${result.kind}`)));
  });
  await new Promise((resolve) => setTimeout(resolve, 0));
  return steps;
}

test("原版交完、回了话再取源代码；正文是从框里读的取那个框，框找不到了、himind 没开的不取（防：用户干等着转圈；取成了没内容的外层）", async () => {
  assert.deepEqual(await saved(), ["/v1/page", "回话 ok", "取第 7 条 标签页 3 框 0"]);
  const frame = { src: "https://in.com/x", width: 1200, height: 800 };
  assert.deepEqual(await saved({ frame }), ["/v1/page", "回话 ok", "取第 7 条 标签页 3 框 5"]);
  assert.deepEqual(await saved({ frame: { ...frame, width: 300 } }), ["/v1/page", "回话 ok"]);
  assert.deepEqual(await saved({ answer: null }), ["回话 connection"]);
});
