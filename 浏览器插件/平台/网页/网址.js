(() => {
  "use strict";

  // 一个网页认哪一条（网页这条线第 02 张）：同一篇从不同地方点进来，网址后面带的尾巴不一样，存的要是同一条。
  // 认法和后台的 app/Sources/Agent/Collect/WebLink.swift 一样，两边照同一份样例核对（app/Tests/Samples/WebLinks.json）：
  // 网站名（小写）＋路径＋问号后面的，去掉跟踪用的几样和页内锚点；http、https 当同一个；`#/`、`#!` 开头的是单页网站的地址，留着。
  const TRACKERS = new Set([
    "fbclid", "gclid", "gbraid", "wbraid", "dclid", "msclkid", "yclid", "twclid", "igshid", "igsh", "mc_cid", "mc_eid", "mkt_tok",
    "_hsenc", "_hsmi", "spm", "scm", "ref_src", "ref_url", "vd_source", "share_source", "share_medium", "share_token",
  ]);

  function tracking(pair) {
    const name = pair.split("=")[0].toLowerCase();
    return name.startsWith("utm_") || TRACKERS.has(name);
  }

  /** { key 认同一条用的, url 存下来的地址, host 网站（不带 www.） }；不是网上的地址是 null */
  function linkOf(address) {
    let page;
    try {
      page = new URL(address);
    } catch {
      return null;
    }
    if (page.protocol !== "https:" && page.protocol !== "http:") return null;
    const kept = page.search.slice(1).split("&").filter((pair) => pair && !tracking(pair));
    const place = /^#[/!]/.test(page.hash) ? page.hash : "";
    const key = page.host + page.pathname + (kept.length ? `?${kept.join("&")}` : "") + place;
    return { key, url: `${page.protocol}//${key}`, host: page.host.replace(/^www\./, "") };
  }

  globalThis.HimindWebLink = Object.freeze({ linkOf });
})();
