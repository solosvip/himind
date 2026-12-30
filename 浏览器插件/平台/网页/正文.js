(() => {
  "use strict";

  // 从用户正看的网页里取正文（网页这条线第 02 张）。平时不在网页里，点了保存才和 第三方/defuddle 一起放进来（后台.js 的 himind:webReader）。
  // 正文是哪一块由 Defuddle 认（去掉导航、广告、推荐）；只用它不联网的那一种，不向任何网站发请求，也不改用户正看的网页。
  // 取到的再理一遍：图换成真实地址（懒加载的在 data-src、srcset 里），链接写全，事件去掉，公式写成 LaTeX，最后照 XHTML 序列化（后台照 XML 读）。
  // 没认出正文的（看板、应用这类）交整页看得见的字，注明没认出。网页没写的（作者、时间）留空，不猜。
  const SPACE = /\s+/g;
  const LAZY = ["data-src", "data-original", "data-lazy-src", "data-actualsrc", "data-echo"];
  const XML_NAME = /^[A-Za-z_][\w.-]*$/;
  // XML 1.0 不许有的控制字符：有一个后台整篇都读不了
  const NOT_XML = /[\u0000-\u0008\u000B\u000C\u000E-\u001F\uFFFE\uFFFF]/g;
  // 认出来的字太少、又只占整页一小块的，当没认出
  const ENOUGH = 200;
  const SHARE = 0.3;
  // 显示出来不到这么大的图是图标、表情（和 Defuddle 一样的界线）
  const TINY = 33;
  // 盖住窗口这么多的框算占了画面的大半；这样的框里，广告、播放器、地图、人机验证、同意条款的不是正文
  const MOST_OF_VIEW = 0.5;
  const NOT_AN_ARTICLE = new RegExp("doubleclick|googlesyndication|googleadservices|adsystem|youtube(-nocookie)?\\.com/embed|vimeo\\.com/video"
    + "|/player[./]|google\\.com/maps|recaptcha|hcaptcha|challenges\\.cloudflare|consent", "i");
  const NOT_BY_NAME = /(^|[-_ ])(ads?|advert\w*|google_ads\w*|aswift\w*|captcha|consent|player)([-_ \d]|$)/i;

  const line = (text) => String(text || "").replace(SPACE, " ").trim();

  function absolute(address) {
    try {
      const url = new URL(String(address || "").trim(), document.baseURI);
      return /^https?:$/.test(url.protocol) ? url.href : "";
    } catch {
      return "";
    }
  }

  function meta(...names) {
    for (const name of names) {
      const found = document.querySelector(`meta[property="${name}"], meta[name="${name}"]`);
      const text = line(found?.getAttribute("content"));
      if (text) return text;
    }
    return "";
  }

  /** srcset 里最大的那张 */
  function largest(srcset) {
    let best = { size: 0, url: "" };
    for (const one of String(srcset || "").split(/,\s+/)) {
      const [address, size] = one.trim().split(/\s+/);
      const value = parseFloat(size) || 1;
      if (address && value > best.size) best = { size: value, url: absolute(address) };
    }
    return best.url;
  }

  function pictureOf(image) {
    for (const name of LAZY) {
      const url = image.getAttribute(name) && absolute(image.getAttribute(name));
      if (url) return url;
    }
    return absolute(image.getAttribute("src")) || largest(image.getAttribute("srcset") || image.getAttribute("data-srcset"));
  }

  /** 放进一份不联网的空白文档里理，不会去下图 */
  function inertBox(html) {
    const inert = new DOMParser().parseFromString(html, "text/html");
    const box = inert.createElement("div");
    box.append(...inert.body.childNodes);
    return box;
  }

  /** 网页上已经显示出来、又确实很小的图（图标、表情）的地址。还没滚到的图这时是一个小占位，Defuddle 会把它们也当小图丢掉，所以不用它判 */
  function tinyPictures() {
    const shown = [...document.images].filter((one) => one.complete && one.naturalWidth > 0 && /^https?:/.test(one.currentSrc));
    return new Set(shown.filter((one) => {
      const { width, height } = one.getBoundingClientRect();
      return width > 0 && height > 0 && (width < TINY || height < TINY);
    }).map((one) => pictureOf(one)));
  }

  /** 中文「如下：」后面跟的短列表：Defuddle 只认英文冒号，会当成作者、日期那种小列表丢掉。照不丢的那一份补回来 */
  function restoreLists(box, options) {
    const introduced = (list) => /：$/.test(line(list.previousElementSibling?.textContent));
    if (![...document.querySelectorAll("ul, ol")].some(introduced)) return;
    const whole = inertBox(new globalThis.Defuddle(document, { ...options, removeContentPatterns: false }).parse()?.content || "");
    for (const list of whole.querySelectorAll("ul, ol")) {
      const text = line(list.textContent);
      if (!introduced(list) || !text || [...box.querySelectorAll("ul, ol")].some((one) => line(one.textContent) === text)) continue;
      const before = line(list.previousElementSibling.textContent);
      const place = [...box.querySelectorAll(list.previousElementSibling.localName)].find((one) => line(one.textContent) === before);
      place?.after(box.ownerDocument.importNode(list, true));
    }
  }

  /** 正文那一块理好、写成 XHTML */
  function tidy(box, title) {
    const inert = box.ownerDocument;
    // 大标题 himind 自己写，正文里不再来一遍
    const heading = box.querySelector("h1, h2");
    if (heading && line(heading.textContent) === title) heading.remove();
    for (const drawing of box.querySelectorAll("svg")) drawing.remove();
    for (const formula of box.querySelectorAll("math")) {
      const code = inert.createElement("code");
      code.textContent = formula.getAttribute("data-latex") || formula.querySelector("annotation")?.textContent || formula.textContent;
      formula.replaceWith(code);
    }
    const tiny = tinyPictures();
    for (const image of box.querySelectorAll("img")) {
      const url = pictureOf(image);
      const alt = image.getAttribute("alt");
      for (const attribute of [...image.attributes]) image.removeAttributeNode(attribute);
      if (!url || tiny.has(url)) image.remove();
      else {
        image.setAttribute("src", url);
        if (alt) image.setAttribute("alt", alt);
      }
    }
    for (const element of box.querySelectorAll("*")) {
      for (const attribute of [...element.attributes]) {
        if (/^on/i.test(attribute.name) || (!attribute.namespaceURI && !XML_NAME.test(attribute.name))) element.removeAttributeNode(attribute);
      }
      if (element.localName === "a" && element.hasAttribute("href")) element.setAttribute("href", absolute(element.getAttribute("href")));
    }
    return { xhtml: new XMLSerializer().serializeToString(box).replace(NOT_XML, ""), length: line(box.textContent).length };
  }

  /** 整页看得见的字：一行一段 */
  function wholePage(text) {
    const inert = document.implementation.createHTMLDocument("");
    const box = inert.createElement("div");
    for (const row of text.split("\n").map(line).filter(Boolean)) {
      const paragraph = inert.createElement("p");
      paragraph.textContent = row;
      box.append(paragraph);
    }
    return new XMLSerializer().serializeToString(box).replace(NOT_XML, "");
  }

  /** 标题和网站名（怎么认在 名字.js） */
  function names(found) {
    const declared = ["og:site_name", "application-name", "apple-mobile-web-app-title"].map((name) => meta(name));
    const headings = [...document.querySelectorAll("h1")].map((one) => one.textContent);
    const { hostname: host, pathname: path } = location;
    return globalThis.HimindWebNames.names({ tab: document.title, given: meta("og:title", "twitter:title"), found, declared, headings, host, path });
  }

  /** 框在窗口里露出多少 */
  function shownArea(frame) {
    const { left, right, top, bottom } = frame.getBoundingClientRect();
    const width = Math.min(right, innerWidth) - Math.max(left, 0);
    const height = Math.min(bottom, innerHeight) - Math.max(top, 0);
    return Math.max(0, width) * Math.max(0, height);
  }

  /** 占了画面大半、像是装着这一页内容的那个框：回它的地址和里面多宽多高（后台.js 照这个找到它）；没有是 null */
  function bigFrame() {
    const frame = [...document.querySelectorAll("iframe")].find((one) => shownArea(one) >= innerWidth * innerHeight * MOST_OF_VIEW
      && getComputedStyle(one).visibility === "visible" && !NOT_AN_ARTICLE.test(one.src) && !NOT_BY_NAME.test(`${one.id} ${one.title}`));
    if (!frame) return null;
    const { paddingLeft, paddingRight, paddingTop, paddingBottom } = getComputedStyle(frame);
    return {
      src: frame.src,
      width: frame.clientWidth - parseFloat(paddingLeft) - parseFloat(paddingRight),
      height: frame.clientHeight - parseFloat(paddingTop) - parseFloat(paddingBottom),
    };
  }

  /** 发布时间，秒；只写了日子的算当地那一天，读不出来是 null */
  function published(text) {
    const day = /^(\d{4})-(\d{1,2})-(\d{1,2})$/.exec(line(text));
    const time = day ? new Date(+day[1], +day[2] - 1, +day[3]).getTime() : Date.parse(line(text));
    return Number.isFinite(time) ? Math.floor(time / 1000) : null;
  }

  /** 网站图标：大的那种（给手机桌面用的）先，再是写明尺寸的 png，都没有用网站根上那一个；svg 后台画不了，不要 */
  function icon() {
    const links = [...document.querySelectorAll("link[rel~='icon'], link[rel^='apple-touch-icon']")]
      .filter((one) => !/svg/i.test(one.type) && !/\.svg(\?|$)/i.test(one.getAttribute("href") || ""))
      .map((one) => ({ url: absolute(one.getAttribute("href")), size: one.rel.startsWith("apple") ? 180 : parseInt(one.sizes?.value, 10) || 16 }))
      .filter((one) => one.url)
      .sort((a, b) => b.size - a.size);
    return links[0]?.url || absolute("/favicon.ico");
  }

  /** 用 Defuddle 认一遍这份网页：回它认出的几样和正文那一块（认不出、出错的是 null） */
  function parse() {
    const options = { url: document.URL, useAsync: false, removeSmallImages: false };
    try {
      const found = new globalThis.Defuddle(document, options).parse();
      const box = found?.content ? inertBox(found.content) : null;
      if (box) restoreLists(box, options);
      return { found, box };
    } catch {
      return { found: null, box: null }; // 认正文时出错的照没认出办
    }
  }

  /** 正文：认出来的那一块；没认出的是整页看得见的字。length 是交出去的有多少字 */
  function body(box, title) {
    const article = box ? tidy(box, title) : { xhtml: "", length: 0 };
    const visible = document.body?.innerText || "";
    const recognized = article.length > 0 && (article.length >= ENOUGH || article.length >= line(visible).length * SHARE);
    return recognized ? { content: article.xhtml, recognized, length: article.length }
      : { content: wholePage(visible), recognized, length: line(visible).length };
  }

  function read(link) {
    const { found, box } = parse();
    const { title, site, owner, generic } = names(found);
    const { content, recognized, length } = body(box, title);
    const author = line(found?.author) || owner || "";
    // 这一层没几个字、又有一个框占了画面大半的（claude.ai 的 Artifact 这类），内容多半在框里
    const frame = length < ENOUGH ? bigFrame() : null;
    return {
      url: link.url,
      title,
      site,
      author: author === site ? "" : author,
      published: published(found?.published),
      // 网站给的标题是全站通用的，简介、封面也是：不要，列表写正文开头、拿原版的截图当封面
      description: generic ? "" : line(found?.description),
      icon: icon(),
      cover: generic ? "" : absolute(meta("og:image", "twitter:image")) || "",
      content,
      recognized,
      ...(frame && { frame }),
    };
  }

  /** 在框里认正文（放进框里以后后台叫）：字不够多的、整个框是在放视频的回 null，照外层的 */
  function readFrame(title) {
    if ([...document.querySelectorAll("video")].some((one) => shownArea(one) >= innerWidth * innerHeight * MOST_OF_VIEW)) return null;
    const inside = body(parse().box, title);
    return inside.length >= ENOUGH ? { content: inside.content, recognized: inside.recognized } : null;
  }

  globalThis.HimindWebPage = Object.freeze({ read, readFrame });
})();
