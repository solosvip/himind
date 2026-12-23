// 普通网页的小圆钮在哪些网站上不出现、整个关没关（网页这条线第 04 张）。真源在 himind 的设置里，插件在自己的存储里记一份，网页照这一份画：
// 存储变了，开着的网页自己跟着变，不用刷新。
// 右键「不再显示」当场就记下，再告诉 himind；himind 没开时先攒着（pending），下回问到了一起交。
(() => {
  "use strict";
  const KEY = "webDot";
  const EMPTY = Object.freeze({ on: true, hidden: [], pending: [] });
  const unique = (all) => [...new Set(all)];
  let line = Promise.resolve();

  async function read() {
    return { ...EMPTY, ...(await chrome.storage.local.get(KEY))[KEY] };
  }

  /** 问一次 himind；hide 是刚关掉的那个网站。回现在照着画的那一份 */
  async function ask(requestLocal, hide) {
    const was = await read();
    const pending = unique([...was.pending, ...(hide ? [hide] : [])]);
    // 先记下再问：himind 回话慢、没开，网页上都是立刻不见
    if (hide) await chrome.storage.local.set({ [KEY]: { ...was, hidden: unique([...was.hidden, hide]), pending } });
    const { API, VERSION } = globalThis.HimindProtocol;
    const result = await requestLocal(API.webDot, { version: VERSION, hide: pending });
    const fresh = result.kind === "ok" ? result.data : null;
    if (typeof fresh?.on !== "boolean" || !Array.isArray(fresh.hidden)) return read();
    const next = { on: fresh.on, hidden: fresh.hidden.map(String), pending: [] };
    if (JSON.stringify(next) !== JSON.stringify(await read())) await chrome.storage.local.set({ [KEY]: next });
    return next;
  }

  /** 一个一个来：两个网页同时来问，后写的不会把先写的盖掉 */
  function update(requestLocal, hide = null) {
    const turn = line.then(() => ask(requestLocal, hide));
    line = turn.catch(() => {});
    return turn;
  }

  globalThis.HimindWebDot = Object.freeze({ KEY, update });
})();
