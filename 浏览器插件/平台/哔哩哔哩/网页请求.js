(() => {
  "use strict";

  // 旁听哔哩哔哩网页自己向接口要来的东西（哔哩哔哩这条线第 06、08 张）：装在页面自己那一层（MAIN），document_start 就装上，排在用它的几份前面。
  // 换视频、换集不重新载入页面，播放地址（播放地址.js）、字幕单子（字幕单子.js）都是网页那时才去要的，这里在回来时把那一份交给说过要听的。
  // 只读不改、不另外去要，任何一步出错都吞掉，绝不影响哔哩哔哩本身。
  const listeners = []; // { path, remember }

  /** 地址的路径合 path 的回话（已经读成 JSON），回来一份就叫一次 remember */
  const listen = (path, remember) => void listeners.push({ path, remember });

  function listening(url) {
    const { pathname } = new URL(String(url || ""), location.href);
    return listeners.filter((one) => one.path.test(pathname));
  }

  function tell(those, body) {
    for (const one of those) {
      try {
        one.remember(body);
      } catch {
        // 回话不像样：这一份不记
      }
    }
  }

  const originalFetch = globalThis.fetch;
  if (typeof originalFetch === "function") {
    globalThis.fetch = function himindFetch(...args) {
      const answer = originalFetch.apply(this, args);
      try {
        const those = listening(args[0]?.url ?? args[0]);
        if (those.length) answer.then((response) => response.clone().json()).then((body) => tell(those, body)).catch(() => {});
      } catch {
        // 认不出是要什么的：不看
      }
      return answer;
    };
  }

  const originalOpen = globalThis.XMLHttpRequest?.prototype.open;
  if (originalOpen) {
    XMLHttpRequest.prototype.open = function himindOpen(method, url, ...rest) {
      try {
        const those = listening(url);
        if (those.length) {
          this.addEventListener("load", () => {
            try {
              tell(those, this.responseType === "json" ? this.response : JSON.parse(this.responseText));
            } catch {
              // 不是 JSON、读不了：这一份不记，哔哩哔哩照常
            }
          }, { once: true });
        }
      } catch {
        // 同上
      }
      return originalOpen.call(this, method, url, ...rest);
    };
  }

  /** 照集的编号（cid）只留最近几集：一个页面开一天能换几百条 */
  function recent(keep = 8) {
    const kept = new Map();
    return {
      get: (cid) => kept.get(cid),
      set(cid, value) {
        kept.delete(cid);
        kept.set(cid, value);
        if (kept.size > keep) kept.delete(kept.keys().next().value);
      },
    };
  }

  globalThis.HimindBiliRequests = Object.freeze({ listen, recent });
})();
