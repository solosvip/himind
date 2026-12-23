"use strict";

// 插件后台：网页里的按钮不能直接连本机 himind，由这里转交。只转发，不存任何收藏的内容；
// 只记两样，himind 没开时照它们走：哪些来源开着自动保存（autoSaveOf），普通网页的小圆钮在哪些网站上关了（小圆钮设置.js）。
// 自己向 himind 报到、比 himind 带的那份旧就自己重新加载：在 报到.js。会动的网页的源代码怎么取：在 源代码.js。
importScripts("通用/协议.js", "报到.js", "小圆钮设置.js", "源代码.js");

const protocol = globalThis.HimindProtocol;
const REQUEST_TIMEOUT_MS = 10000;
// 交原版：几十 MB，himind 还要拆开，等久一些
const PAGE_TIMEOUT_MS = 30000;

async function requestLocal(path, body) {
  const json = JSON.stringify(body);
  if (new Blob([json]).size > protocol.MAX_BODY_BYTES) {
    return { kind: "rejected", error: "此内容连同评论过大，himind 无法接收" };
  }
  return post(path, json, "application/json", REQUEST_TIMEOUT_MS);
}

async function post(path, body, type, within) {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), within);
  try {
    const response = await fetch(protocol.localUrl(path), {
      method: "POST",
      headers: { "Content-Type": type },
      body,
      signal: controller.signal,
    });
    const data = await response.json().catch(() => ({}));
    if (!response.ok) return { kind: "rejected", error: String(data.error || "himind 未能保存此内容") };
    return { kind: "ok", data };
  } catch {
    return { kind: "connection" };
  } finally {
    clearTimeout(timeout);
  }
}

const ROUTES = Object.freeze({
  "himind:collect": protocol.API.collect,
  "himind:collected": protocol.API.collected,
  "himind:uncollect": protocol.API.uncollect,
});

// 自动保存开没开（公众号这条线第 05 张）：每回打开文章时问 himind 一次，问到了记进插件自己的存储；
// 没问到（himind 没开、旧版 himind 没有这个接口）照上回记下的，从没问到过就当关着。
// 只读：插件这边改不了，开关只在 himind 的设置「收集」页里
const AUTO_SAVE_KEY = "autoSave";

// 推文（公众号这条线第 17 张）只存收件箱里等着的那几条：member 是推文编号，himind 回 waiting 说它在不在收件箱里。
// 没问到就不存（存不进去，也说不清它在不在收件箱里），也不照记下的走
async function autoSaveOf(source, member) {
  const tweet = source === "x";
  const result = await requestLocal(protocol.API.autoSave, tweet ? { version: protocol.VERSION, source, member } : { version: protocol.VERSION });
  const fresh = result.kind === "ok" ? result.data?.auto_save : null;
  if (tweet) return { on: fresh?.x === true && result.data?.waiting === true };
  if (fresh && typeof fresh === "object" && !Array.isArray(fresh)) {
    await chrome.storage.local.set({ [AUTO_SAVE_KEY]: fresh });
    return { on: fresh[source] === true };
  }
  const saved = (await chrome.storage.local.get(AUTO_SAVE_KEY))[AUTO_SAVE_KEY];
  return { on: saved?.[source] === true };
}

// 报到、自己更新（插件跟着himind走第 02、03 张）在 报到.js
globalThis.HimindHello.start(requestLocal);

// 普通网页点了保存才把取正文的那一份放进去（网页这条线第 02 张）：平时网页里只有小圆钮那一小段。
// 放进最外层；内容在框里的（下面的 readFrame）再放进那一个框，别的框不放
const WEB_READER = ["第三方/defuddle/defuddle.js", "平台/网页/名字.js", "平台/网页/正文.js"];
// 读框里最多等这么久：框一直转着、读不动的照外层的存
const FRAME_TIMEOUT_MS = 3000;
// 框里面多宽多高和外层量的差这么多以内算同一个
const FRAME_SLACK = 4;

const originOf = (address) => {
  try {
    return new URL(address).origin;
  } catch {
    return "";
  }
};

/** 内容在框里的网页（网页这条线第 07 张）：问一遍各个框多大，找到外层说的那一个。回它的编号；找不到是 null */
async function findFrame(tabId, { src, width, height }) {
  const sizes = await chrome.scripting.executeScript({
    target: { tabId, allFrames: true },
    func: () => ({ href: location.href, width: innerWidth, height: innerHeight }),
  });
  const near = (one, other) => Math.abs(one - other) <= FRAME_SLACK;
  const same = sizes.filter(({ frameId, result }) => frameId !== 0 && result && near(result.width, width) && near(result.height, height));
  const match = same.find(({ result }) => originOf(result.href) === originOf(src)) || same[0];
  return match ? match.frameId : null;
}

/** 放进那个框里读正文。找不到、读不到回 null */
async function readFrame(tabId, { title, ...frame }) {
  const frameId = await findFrame(tabId, frame);
  if (frameId === null) return null;
  const target = { tabId, frameIds: [frameId] };
  await chrome.scripting.executeScript({ target, files: WEB_READER });
  const [read] = await chrome.scripting.executeScript({ target, func: (named) => globalThis.HimindWebPage.readFrame(named), args: [title] });
  return read?.result || null;
}

// Chrome 把打好的包放在一个临时文件里，交出来以后马上就删（Chrome 158 起，155 不会）：晚一步去读、去发，都说找不到，那个包等多久也回不来。
// 所以一交出来当场读进内存；还是扑了空的重打一个，打这么多回都没读到算没打成
const PACK_TRIES = 6;

/** 请 Chrome 把这一页整个打包：回 { size, bytes }；太大的不读，bytes 是 null；没打成是 null */
async function packPage(tabId) {
  for (let tried = 0; tried < PACK_TRIES; tried += 1) {
    const pack = await new Promise((resolve) => {
      chrome.pageCapture.saveAsMHTML({ tabId }, (blob) => {
        if (chrome.runtime.lastError || !blob) return resolve(null);
        const { size } = blob;
        if (size > protocol.MAX_PAGE_BYTES) return resolve({ size, bytes: null });
        blob.arrayBuffer().then((bytes) => resolve({ size, bytes }), () => resolve("gone"));
      });
    });
    if (pack !== "gone") return pack;
  }
  return null;
}

// 普通网页的原版（网页这条线第 03 张）：整页打包（样式、图、页内的框都在里面）直接转给本机 himind，不留着。
// 打不成包、太大的也告诉 himind 为什么，详情里照它说；回给网页里的是 problem
async function sendPage(tabId, { item, width, height }) {
  const pack = await packPage(tabId);
  const { notPacked, tooBig } = protocol.PAGE_PROBLEMS;
  const problem = !pack ? notPacked : pack.bytes ? null : tooBig;
  const result = await post(protocol.pagePath({ item, width, height, problem }), problem ? "" : pack.bytes, "application/octet-stream", PAGE_TIMEOUT_MS);
  return problem ? { kind: "problem", problem } : result;
}

// 会动的网页（网页这条线第 09 张）：原版交完、按钮已经变蓝勾了，再接着取源代码，不让用户多等。
// 正文是从框里读的（frame），动的也是那个框，取它的。没取成不出声：详情照旧看原版
async function sendSource(tabId, item, frame) {
  try {
    const frameId = frame ? await findFrame(tabId, frame) : 0;
    if (frameId !== null) await globalThis.HimindWebSource.send(tabId, frameId, item, post);
  } catch {
    // 标签页关了、这一页不许放程序进去
  }
}

chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  if (message?.type === "himind:webReader") {
    chrome.scripting.executeScript({ target: { tabId: sender.tab.id, frameIds: [0] }, files: WEB_READER })
      .then(() => sendResponse({ ok: true }), () => sendResponse({ ok: false }));
    return true; // 异步回复。
  }
  if (message?.type === "himind:webFrame") {
    const tooSlow = new Promise((resolve) => setTimeout(resolve, FRAME_TIMEOUT_MS, null));
    Promise.race([readFrame(sender.tab.id, message.payload || {}), tooSlow])
      .then((inside) => sendResponse({ inside }), () => sendResponse({ inside: null }));
    return true; // 异步回复。
  }
  if (message?.type === "himind:page") {
    const { frame = null, ...page } = message.payload || {};
    sendPage(sender.tab.id, page).then((result) => {
      sendResponse(result);
      if (result.kind !== "connection") sendSource(sender.tab.id, page.item, frame);
    }, () => sendResponse({ kind: "connection" }));
    return true; // 异步回复。
  }
  if (message?.type === "himind:webDot") {
    globalThis.HimindWebDot.update(requestLocal, message.payload?.hide || null).then(() => sendResponse({}), () => sendResponse({}));
    return true; // 异步回复。
  }
  if (message?.type === "himind:autoSave") {
    const { source, member } = message.payload || {};
    autoSaveOf(String(source || ""), String(member || "")).then(sendResponse, () => sendResponse({ on: false }));
    return true; // 异步回复。
  }
  const path = ROUTES[message?.type];
  if (!path) return false;
  requestLocal(path, message.payload).then(sendResponse);
  return true; // 异步回复。
});
