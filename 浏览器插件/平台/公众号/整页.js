(() => {
  "use strict";

  // 公众号文章页存成原版（公众号这条线第 03 张，2026-12-03 和用户定）：整页留下、只剥外层，不照着样子重画。
  // 整页复制进一份不联网的空白文档（一给图填上地址，留在网页里的复制品就会去微信下图），在复制品上：
  //   - body 里只留标题（#activity-name）、作者那一行（#meta_content）、正文区（#js_content）和套着它们的那几层，
  //     底栏、留言、推荐、弹窗这些外层剥掉；head 里只留样式（<style>、指向样式表的 <link>，地址写全，himind 里远程加载）；
  //   - 卡片（视频号、商品、音乐这些）的隐藏层（shadow DOM）普通复制不带，照浏览器认得的写法 <template shadowrootmode> 一起存，套着的也算；
  //   - 微信自己的小部件（自定义标签、视频播放器）记下存的时候多宽（data-himind-width）：它们的尺寸是微信的程序按这个宽度算死的，
  //     himind 里地方窄了，窗口照它把整个小部件像图片一样等比缩小；
  //   - 懒加载的图换成真实地址、微信的图换成 https，脚本、外部框、点击事件去掉，XML 认不了的名字和字符去掉，照 XHTML 序列化（后台照 XML 读）；
  //   - 插件自己加的（作者那一行最后的保存按钮、悬停说明、提示条、它们的样式）去掉：编号、类名都以 himind- 开头。
  // 只读用户正看的网页（量小部件的宽度也是读），一点不改；不向微信发任何请求。
  const { webUrl } = globalThis.HimindWechatArticle;
  const KEPT = ["activity-name", "meta_content", "js_content"];
  // 写着地址的那几个属性：写全、微信的换成 https（正文里的字不动）
  const URL_ATTRIBUTES = ["src", "href", "data-src", "xlink:href", "poster"];
  const REMOVED = new Set(["script", "noscript", "iframe"]);
  // 插件自己加进网页的（保存按钮、悬停说明、提示条、样式）：提示条、悬停说明挂在 <html> 底下，剥外层剥不到，单独去掉
  const OWN = '[id^="himind-"], [class^="himind-"]';
  // XML 认的名字（不带前缀的）：Word 粘过来的 <o:p>、乱写的属性名后台读不通，整篇拒收
  const XML_NAME = /^[A-Za-z_][A-Za-z0-9_.-]*$/;
  // XML 1.0 不认的字：控制字符、两个非字符、落单的代理项（复制粘贴带进来的）。非字符只能写成 \u 转义：
  // 文件里直接有这两个字，Chrome 认为文件不是 UTF-8，整个插件装不上（单元测试守着）
  const NOT_XML = /[\u0000-\u0008\u000B\u000C\u000E-\u001F\uFFFE\uFFFF]|[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]/g;

  /** 微信自己的小部件：自定义标签（mp-common-videosnap 这些）和视频播放器 */
  const isWidget = (element) => element.localName.includes("-") || element.classList.contains("video_iframe");

  /** 打开着的隐藏层，套着的也算 */
  function shadowRoots(root, found = []) {
    for (const element of root.querySelectorAll("*")) {
      if (!element.shadowRoot) continue;
      found.push(element.shadowRoot);
      shadowRoots(element.shadowRoot, found);
    }
    return found;
  }

  /** 每个元素，连存成 <template> 的隐藏层里的 */
  function allElements(root, found = []) {
    for (const element of root.querySelectorAll("*")) {
      found.push(element);
      if (element.localName === "template") allElements(element.content, found);
    }
    return found;
  }

  /** 地址写全：相对的、省掉协议的（//host/…）照这一页的地址补上；页内锚点、别的写法原样 */
  function absolute(value, base) {
    const text = value.trim();
    if (!text || text.startsWith("#")) return value;
    try {
      const url = new URL(text, base);
      return /^https?:$/.test(url.protocol) ? webUrl(url.href) : value;
    } catch {
      return value;
    }
  }

  function tidy(element, base) {
    for (const attribute of [...element.attributes]) {
      const name = attribute.name;
      if (/^on/i.test(name) || (!attribute.namespaceURI && !XML_NAME.test(name))) element.removeAttributeNode(attribute);
      else if (URL_ATTRIBUTES.includes(name)) attribute.value = absolute(attribute.value, base);
    }
    const lazy = webUrl(element.getAttribute("data-src"));
    if (element.localName === "img" && lazy) element.setAttribute("src", lazy);
    const background = webUrl(element.getAttribute("data-lazy-bgimg"));
    const style = element.getAttribute("style") || "";
    if (background && !/background(-image)?\s*:[^;]*url\(/i.test(style)) element.style.backgroundImage = `url("${background}")`;
    // 样式里写的图（背景图）：微信的换成 https，省掉协议的补上 https
    if (/url\(/i.test(element.getAttribute("style") || "")) {
      element.setAttribute("style", element.getAttribute("style")
        .replace(/url\(\s*(["']?)\s*\/\/(?=[^/])/gi, (whole, quote) => `url(${quote}https://`)
        .replace(/url\(\s*(["']?)\s*(http:\/\/[^"')\s]+)/gi, (whole, quote, url) => `url(${quote}${webUrl(url)}`));
    }
  }

  /** body 里只留要的那几块和套着它们的那几层；head 里只留样式 */
  function stripOuter(copy) {
    const kept = KEPT.map((id) => copy.querySelector(`#${id}`)).filter(Boolean);
    const path = new Set();
    for (const element of kept) for (let up = element.parentElement; up; up = up.parentElement) path.add(up);
    const prune = (element) => {
      for (const child of [...element.children]) {
        if (kept.includes(child)) continue;
        if (path.has(child)) prune(child);
        else child.remove();
      }
    };
    const body = copy.querySelector("body");
    if (body) prune(body);
    for (const child of [...(copy.querySelector("head")?.children || [])]) {
      const sheet = child.localName === "link" && /(^|\s)stylesheet(\s|$)/i.test(child.getAttribute("rel") || "");
      if (child.localName !== "style" && !sheet) child.remove();
    }
  }

  /** 整页剥掉外层，照 XHTML 序列化；没有正文区回空的。短文（有 #js_text_desc、没有正文区，第 08 张）只留样式、body 是空的，
   *  原版由后台照普通图文的样子写进去 */
  function snapshot(doc) {
    const content = doc.getElementById("js_content");
    if (!content && !doc.getElementById("js_text_desc")) return "";
    const live = doc.documentElement;
    const inert = doc.implementation.createHTMLDocument("");
    const copy = inert.importNode(live, true);
    inert.replaceChild(copy, inert.documentElement);
    // 复制品和原页面一个对一个（深复制，先后一样）：隐藏层、小部件的宽度从原页面读，写到复制品上
    const twins = [copy, ...copy.querySelectorAll("*")];
    const roots = shadowRoots(doc);
    const widgets = content ? [...content.querySelectorAll("*")].filter(isWidget) : [];
    const outer = new Set(widgets.filter((widget) => !widgets.some((other) => other !== widget && other.contains(widget))));
    [live, ...live.querySelectorAll("*")].forEach((element, at) => {
      const twin = twins[at];
      if (element.shadowRoot) {
        const template = inert.createElement("template");
        template.setAttribute("shadowrootmode", element.shadowRoot.mode);
        template.innerHTML = element.shadowRoot.getHTML({ shadowRoots: roots });
        twin.prepend(template);
      }
      if (outer.has(element)) twin.setAttribute("data-himind-width", String(Math.round(element.getBoundingClientRect().width * 100) / 100));
    });
    for (const element of copy.querySelectorAll(OWN)) element.remove();
    stripOuter(copy);
    for (const element of allElements(copy)) if (REMOVED.has(element.localName)) element.remove();
    // 名字认不了的拆掉（标签不要、孩子留着），再整理每个元素
    for (const element of allElements(copy).reverse()) if (!XML_NAME.test(element.localName)) element.replaceWith(...element.childNodes);
    for (const element of [copy, ...allElements(copy)]) tidy(element, doc.URL);
    // 原始页面里正文区藏着，等页面脚本显示出来；存下来的不能还藏着
    const body = copy.querySelector("#js_content");
    body?.style.removeProperty("visibility");
    body?.style.removeProperty("opacity");
    // 浏览器把不换行空格写成 &nbsp;（HTML 的写法，XML 不认），换回字本身
    return new XMLSerializer().serializeToString(copy).replace(/&nbsp;/g, " ").replace(NOT_XML, "");
  }

  globalThis.HimindWechatSnapshot = Object.freeze({ snapshot });
})();
