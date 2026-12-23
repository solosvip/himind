"use strict";

// 插件自己的版本（插件跟着himind走第 02、03 张），由插件后台（后台.js）开起来：
//  - 报到：装上、Chrome 启动、之后每两分钟向 himind 说一声自己在、是哪一版；himind 照它写「已连接」、记下版本。
//    himind 没开时连不上，什么都不做，两分钟后再报。
//  - 自己更新：himind 回话里说它带的插件是哪一版（它每次启动放进自己的固定文件夹），比自己新就重新加载，
//    Chrome 从装插件的那个文件夹重新读一遍，读到新版。同一版只试一次（记在插件自己的存储里）：
//    插件是从别的文件夹装的，读到的还是旧的，之后报到时说一声 stuck，himind 设置页照它请用户重新安装。
//    开着的页面上旧插件留下的按钮和插件断开了，一点就提示刷新页面（通用/保存流程.js 的 stale）。
(() => {
  const protocol = globalThis.HimindProtocol;
  const ALARM = "himind-hello";
  const MINUTES = 2;
  // 为了 himind 带的哪一版重新加载过
  const RELOADED_KEY = "reloadedFor";
  const VERSION_PATTERN = /^\d{1,9}(\.\d{1,9}){0,3}$/;

  /** 版本按段比数字（0.4.10 比 0.4.9 新），和 Chrome 一样：a 新是正数，一样是 0 */
  function compareVersions(a, b) {
    const x = a.split(".").map(Number);
    const y = b.split(".").map(Number);
    for (let i = 0; i < Math.max(x.length, y.length); i += 1) {
      const difference = (x[i] || 0) - (y[i] || 0);
      if (difference) return difference;
    }
    return 0;
  }

  /** requestLocal(path, body)：后台.js 连本机 himind 的那一个，回 { kind: "ok", data } 或连不上、被拒 */
  function start(requestLocal) {
    let reloading = false;

    async function hello() {
      const own = chrome.runtime.getManifest().version;
      const tried = (await chrome.storage.local.get(RELOADED_KEY))[RELOADED_KEY];
      const stuck = typeof tried === "string" && compareVersions(own, tried) < 0;
      const result = await requestLocal(protocol.API.hello, protocol.makeHello({ plugin: own, stuck }));
      const offered = result.kind === "ok" ? result.data?.plugin : null;
      if (reloading || typeof offered !== "string" || !VERSION_PATTERN.test(offered)) return;
      if (offered === tried || compareVersions(offered, own) <= 0) return;
      // 先记下再重新加载：重新加载以后读不到新版的，下回报到照它说 stuck、不再试
      reloading = true;
      await chrome.storage.local.set({ [RELOADED_KEY]: offered });
      chrome.runtime.reload();
    }

    // 每两分钟那一下：已经排着就不重排（后台每回醒来都跑到这里，重排会把计时一直往后推）
    async function keep() {
      if (!(await chrome.alarms.get(ALARM))) await chrome.alarms.create(ALARM, { periodInMinutes: MINUTES });
    }

    chrome.runtime.onInstalled.addListener(() => void hello());
    chrome.runtime.onStartup.addListener(() => void hello());
    chrome.alarms.onAlarm.addListener((alarm) => {
      if (alarm.name === ALARM) void hello();
    });
    void keep();
  }

  globalThis.HimindHello = Object.freeze({ start, compareVersions });
})();
