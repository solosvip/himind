"use strict";

// 会动的网页的源代码（网页这条线第 09 张）：整页打包存下来的是保存那一刻的样子，不会动。
// 这里另取一份网页原来的源代码（网页自己、脚本、样式、图、字体、数据文件），拼成一份交给本机 himind，himind 断网试放，放得动的详情里就放它。
// 只取浏览器为这一页已经取过的，先用浏览器存着的那一份；网页向网站要数据的接口不重新请求（免得替用户在网站上做了什么），
// 只有明摆着是文件的（地址以 .json、.wasm、.glb 这些结尾）才取。别的网站的文件由插件后台取，不带用户的登录。
// 取不全、太大都不算出错：himind 试放不过就照旧看打包的那一份。
(() => {
  const protocol = globalThis.HimindProtocol;
  // 一共最多取这么久。再久 Chrome 会把闲着的插件后台收走
  const WITHIN_MS = 20000;
  const SEND_WITHIN_MS = 30000;
  const AT_ONCE = 6;
  // 目录和零头留这么多
  const SPARE_BYTES = 1024 * 1024;
  const STATIC_FILE = new RegExp(`\\.(${[
    "json|geojson|topojson|csv|tsv|txt|xml|data|bin|wasm", // 数据和程序
    "glb|gltf|obj|mtl|hdr|exr|ktx2?|basis|dds|glsl|frag|vert|riv|lottie", // 立体模型、贴图、动画
    "m?js|css|svg|png|jpe?g|webp|avif|gif|woff2?|ttf|otf|mp3|ogg|wav|m4a|mp4|webm",
  ].join("|")})$`, "i");
  // 先取哪样：少了脚本和样式网页就不成样子，声音和视频最后
  const RANK = Object.freeze({ script: 0, link: 0, css: 1, iframe: 1, img: 2, image: 2, video: 4, audio: 4 });

  // —— 下面两个放进网页里跑，不能用外面的东西

  /** 这一页（或框里那一页）在哪、看得见几个字、取过哪些文件 */
  function look() {
    const files = new Map();
    const add = (url, kind) => {
      const plain = String(url || "").split("#")[0];
      if (plain && !files.has(plain)) files.set(plain, kind);
    };
    for (const { name, initiatorType } of performance.getEntriesByType("resource")) add(name, initiatorType);
    // 浏览器只记得前两百多个，脚本、样式、图照网页里写着的补上
    for (const one of document.querySelectorAll("script[src]")) add(one.src, "script");
    for (const one of document.querySelectorAll("link[rel~=stylesheet]")) add(one.href, "link");
    for (const one of document.images) add(one.currentSrc, "img");
    const words = (document.body?.innerText || "").replace(/\s+/g, " ").trim().length;
    return { at: location.href.split("#")[0], words, files: [...files].map(([url, kind]) => ({ url, kind })) };
  }

  /** 在网页里取一个同网站的文件（浏览器存着的那份只有在这里才读得到）：太大、没取到是 null */
  async function readInside(url, most, within) {
    try {
      const response = await fetch(url, { cache: "force-cache", signal: AbortSignal.timeout(within) });
      if (!response.ok || Number(response.headers.get("content-length")) > most) return null;
      const bytes = new Uint8Array(await response.arrayBuffer());
      if (bytes.length > most) return null;
      let text = "";
      for (let at = 0; at < bytes.length; at += 0x8000) text += String.fromCharCode(...bytes.subarray(at, at + 0x8000));
      return { type: response.headers.get("content-type") || "", base64: btoa(text) };
    } catch {
      return null;
    }
  }

  // —— 下面在插件后台里跑

  const parsed = (url) => {
    try {
      return new URL(url);
    } catch {
      return null;
    }
  };

  /** 这个文件取不取：只取网址开头是 http 的；网页用程序去要的，只有明摆着是文件的才取 */
  function wanted({ url, kind }) {
    const address = parsed(url);
    if (!address || !/^https?:$/.test(address.protocol)) return false;
    if (kind in RANK) return true;
    return !["beacon", "ping"].includes(kind) && STATIC_FILE.test(address.pathname);
  }

  async function readOutside(url, most, within) {
    try {
      const response = await fetch(url, { cache: "force-cache", credentials: "omit", signal: AbortSignal.timeout(within) });
      if (!response.ok || Number(response.headers.get("content-length")) > most) return null;
      const bytes = new Uint8Array(await response.arrayBuffer());
      return bytes.length > most ? null : { type: response.headers.get("content-type") || "", bytes };
    } catch {
      return null;
    }
  }

  /** 拼成一份（后台的 LivePack 照着拆）：目录多长（四个字节，高位在前）、目录、各个文件一个挨一个 */
  function pack({ at, words }, files) {
    const head = new TextEncoder().encode(JSON.stringify({ at, words, files: files.map(({ url, type, bytes }) => ({ url, type, size: bytes.length })) }));
    const length = new DataView(new ArrayBuffer(4));
    length.setUint32(0, head.length);
    return new Blob([length.buffer, head, ...files.map(({ bytes }) => bytes)]);
  }

  /** 取这一页的源代码，拼成一份；网页自己没取到的是 null */
  async function gather(tabId, frameId) {
    const until = Date.now() + WITHIN_MS;
    const target = { tabId, frameIds: [frameId] };
    const run = async (func, args) => (await chrome.scripting.executeScript({ target, func, args }))[0]?.result ?? null;
    const page = await run(look, []);
    const home = parsed(page?.at);
    if (!home || !/^https?:$/.test(home.protocol)) return null;

    let room = protocol.MAX_PAGE_BYTES - SPARE_BYTES;
    const read = async (url) => {
      const left = until - Date.now();
      if (left <= 0) return null;
      let got = null;
      if (parsed(url).origin === home.origin) {
        const inside = await run(readInside, [url, room, left]);
        got = inside && { type: inside.type, bytes: Uint8Array.from(atob(inside.base64), (one) => one.charCodeAt(0)) };
      } else {
        got = await readOutside(url, room, left);
      }
      if (!got || got.bytes.length > room) return null;
      room -= got.bytes.length;
      return { url, ...got };
    };

    // 网页自己先取：它没取到，别的都白取。不让插件后台去取它：那边不带登录，取回来的可能是另一页
    const self = await read(page.at);
    if (!self) return null;
    const rest = page.files.filter((one) => one.url !== page.at && wanted(one))
      .map((one, order) => ({ ...one, order, rank: RANK[one.kind] ?? 3 }))
      .sort((a, b) => a.rank - b.rank || a.order - b.order)
      .slice(0, protocol.MAX_LIVE_FILES - 1);
    const got = [];
    let next = 0;
    const worker = async () => {
      while (next < rest.length) {
        const mine = next;
        next += 1;
        got[mine] = await read(rest[mine].url).catch(() => null);
      }
    };
    await Promise.all(Array.from({ length: AT_ONCE }, worker));
    return pack(page, [self, ...got.filter(Boolean)]);
  }

  /** 取好交给本机 himind。post 是 后台.js 的那一个；没取成、没交成都不出声，详情照旧看打包的那一份 */
  async function send(tabId, frameId, item, post) {
    const body = await gather(tabId, frameId);
    return body && post(protocol.livePath(item), body, "application/octet-stream", SEND_WITHIN_MS);
  }

  globalThis.HimindWebSource = Object.freeze({ send });
})();
