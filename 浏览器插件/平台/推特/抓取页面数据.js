(() => {
  "use strict";

  // 在推特自己的请求返回时顺手看一眼响应，交给 ISOLATED 那边缓存。只读不改：
  // 任何一步出错都吞掉，绝不影响推特页面本身。
  // 「在网页里观察请求已完成的响应」这个思路参考了开源项目 prinsss/twitter-web-exporter（MIT License）；
  // 没有复用它的源代码、SVG 或样式，也没有复制用户原来油猴脚本的代码。
  const extractor = globalThis.HimindXExtract;
  const parse = JSON.parse; // 下面会接管 JSON.parse；自己拆响应用原来的，免得同一份收两遍。

  function publish(body) {
    try {
      const response = typeof body === "string" ? (body ? parse.call(JSON, body) : null) : body;
      if (!response || typeof response !== "object") return;
      const { tweets, promotedIds } = extractor.extract(response);
      if (!tweets.length && !promotedIds.length) return;
      window.postMessage(
        { channel: "himind-save", kind: "x-tweets", tweets, promotedIds },
        window.location.origin,
      );
    } catch {
      // 不是 JSON 或格式变了：这次不收，推特照常。
    }
  }

  // 旧版推特的 GraphQL 全走 XMLHttpRequest（2026-10 在真推特上核实）；新版（2026-12）改走 fetch，见下面。
  const originalOpen = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function himindOpen(method, url, ...rest) {
    try {
      this.__himindUrl = String(url || "");
      if (!this.__himindHooked && extractor.isGraphqlUrl(this.__himindUrl)) {
        this.__himindHooked = true;
        this.addEventListener("load", () => {
          try {
            if (!extractor.isGraphqlUrl(this.__himindUrl)) return; // 同一个请求对象被拿去发别的请求。
            const type = this.responseType;
            if (type === "json") publish(this.response);
            else if (type === "" || type === "text") publish(this.responseText);
          } catch {
            // 同上。
          }
        });
      }
    } catch {
      // 同上。
    }
    return originalOpen.call(this, method, url, ...rest);
  };

  // 新版推特（2026-12 起）的 GraphQL 走 fetch：先复制一份响应再读，推特自己读到的仍是原件。
  const originalFetch = window.fetch;
  if (typeof originalFetch === "function") {
    window.fetch = function himindFetch(input) {
      const pending = originalFetch.apply(this, arguments);
      try {
        const url = typeof input === "string" ? input : input?.url || String(input || "");
        if (extractor.isGraphqlUrl(url)) {
          pending
            .then((response) => response.clone().text())
            .then(publish)
            .catch(() => {});
        }
      } catch {
        // 同上。
      }
      return pending;
    };
  }

  // 新版推特（2026-12）直接打开一条推文的链接（刷新、新标签页、从 himind 收件箱打开）时，这条推文和评论不另发请求，
  // 跟着网页一起送来，由推特自己用 JSON.parse 拆开；拆出来和详情请求的结果一样，是 {"data":{…}}。
  // 这里跟着看一眼：只看以 {"data": 开头、带 rest_id 的长字符串，别的原样放过；推特拿到的仍是它自己拆出来的那份。
  JSON.parse = function himindParse(text) {
    const value = parse.apply(this, arguments);
    try {
      if (typeof text === "string" && text.length > 200 && text.startsWith('{"data":') && text.includes('"rest_id"')) publish(value);
    } catch {
      // 同上。
    }
    return value;
  };
})();
