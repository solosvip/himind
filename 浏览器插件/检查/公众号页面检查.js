(() => {
  "use strict";

  // 公众号文章页的检查（跑检查.sh 在仿公众号页面里装上它再逐条调用）：每条拿插件读出来的结果，
  // 对了回 true，不对回一段说明（实际是什么），跑检查.sh 照它打 ✓ 或 ✗。
  const XHTML = "http://www.w3.org/1999/xhtml";
  const parse = (read) => new DOMParser().parseFromString(read.raw.page, "application/xml");
  const verdict = (ok, detail) => (ok ? true : JSON.stringify(detail));
  /** 存成 <template> 的隐藏层：照 XML 读时孩子就在 template 底下，照 HTML 读时在 content 里 */
  const inside = (template) => template && (template.content || template);

  /** 标题、公众号名、署名、摘要、短链接、封面、头像、原创标、发布时间；登录凭据不交出去 */
  function fields(read, page) {
    const r = read.raw || {};
    const sent = JSON.stringify(HimindWechatArticle.prepare(page, "save").payload);
    const ok = read.key === "MzkxMjM0NTY3OA==_2247480001_1" && r.title === "虚构的公众号文章" && r.account.name === "虚构公众号"
      && r.author === "张三" && r.summary === "一句话摘要" && r.url === "https://mp.weixin.qq.com/s/FakeShortLink01"
      && r.cover === "https://mmbiz.qpic.cn/fake/cover.jpg" && r.account.avatar === "https://mmbiz.qpic.cn/fake/avatar.png"
      && r.original === true && r.published === 1796176800 && !sent.includes("SECRET");
    return verdict(ok, { ...read, raw: { ...r, page: undefined } });
  }

  /** 浏览器写的 XHTML 照 XML 读得通；Word 粘来的标签、乱写的属性名、控制字符去掉，字留着；不换行空格是字 */
  function xhtml(read) {
    const text = read.raw.page;
    const doc = parse(read);
    const root = doc.documentElement;
    const ok = !doc.querySelector("parsererror") && root.namespaceURI === XHTML && root.localName === "html" && !!doc.getElementById("js_content")
      && !text.includes("&nbsp;") && text.includes(" 和不换行空格") && text.includes("Word 粘来的一段，夹着退格的字")
      && !text.includes("o:p") && !text.includes("data-x@y");
    return ok ? true : text.slice(0, 300);
  }

  /** 懒加载的图换成真实地址、http 换成 https，背景图、SVG 里的图都在；正文字里写的地址不改 */
  function images(read) {
    const doc = parse(read);
    const srcs = [...doc.querySelectorAll("#js_content img")].filter((img) => !img.closest("template")).map((img) => img.getAttribute("src"));
    const styles = [...doc.querySelectorAll("section")].map((section) => section.getAttribute("style") || "").join(" | ");
    const svg = doc.getElementsByTagNameNS("http://www.w3.org/2000/svg", "image")[0]?.getAttribute("href");
    const ok = srcs.join() === "https://mmbiz.qpic.cn/fake/body-1.jpg,https://mmbiz.qpic.cn/fake/body-2.jpg"
      && styles.includes("https://mmbiz.qpic.cn/fake/bg-lazy.png") && styles.includes("https://mmbiz.qpic.cn/fake/bg.png")
      && svg === "https://mmbiz.qpic.cn/fake/svg.png" && read.raw.page.includes("提到 http://mmbiz.qpic.cn/text 这个地址");
    return verdict(ok, { srcs, styles, svg });
  }

  /** 去掉藏正文的样式、脚本、点击事件；用户正看的网页原样不动 */
  function clean(read) {
    const doc = parse(read);
    const live = document.getElementById("js_content");
    const handlers = [...doc.getElementsByTagName("*")].some((element) => [...element.attributes].some((a) => /^on/i.test(a.name)));
    const cleaned = !/visibility|opacity/.test(doc.getElementById("js_content").getAttribute("style") || "")
      && !doc.getElementsByTagName("script").length && !handlers;
    const untouched = live.style.visibility === "hidden" && !!live.querySelector("script") && !!live.querySelector("[onclick]")
      && !live.querySelector('img[src^="https://mmbiz.qpic.cn/fake/body-1"]') && !document.querySelector("template, [data-himind-width]");
    return verdict(cleaned && untouched, { cleaned, untouched });
  }

  /** 只剥外层：标题、作者那一行、正文和套着它们的那几层原样在，外层剥掉；head 只留样式，样式表地址写全 */
  function outer(read) {
    const doc = parse(read);
    const has = (selector) => !!doc.querySelector(selector);
    const head = [...doc.querySelector("head").children].map((e) => e.localName + (e.getAttribute("href") ? ":" + e.getAttribute("href") : ""));
    const wrappers = "#js_article.rich_media > #js_base_container > #page-content.rich_media_area_primary"
      + " > .rich_media_area_primary_inner > #img-content.rich_media_wrp";
    const kept = has("body#activity-detail.zh_CN") && has(`${wrappers} > #activity-name`)
      && has("#img-content > #meta_content") && has("#img-content > #js_content");
    const gone = !has("#js_toobar3") && !has("#js_pc_qr_code") && !has("#js_novel_card") && !has(".weui-dialog");
    const style = doc.querySelector("head style")?.textContent || "";
    // 插件自己加的（作者那一行最后的保存按钮、悬停说明、它们的样式）网页上有，原版里没有
    const live = !!document.querySelector("#meta_content > .himind-save-button") && !!document.getElementById("himind-tooltip");
    const own = has('[id^="himind-"]') || has('[class^="himind-"]');
    const ok = kept && gone && live && !own && head.join() === `link:${location.origin}/wx.css,style` && style.includes("p > span");
    return verdict(ok, { kept, gone, live, own, head, style });
  }

  /**
   * 保存按钮是标题下面那一行（原创 · 署名 · 公众号名 · 时间）的最后一项：图标离时间的字和微信自己相邻两项之间一样远
   * （公众号名到时间：右边的空加上继承下来的字距），图标和字的中线对齐，这一行不因为它变高（2026-12-05 用户在小样里定的位置）
   */
  function placed() {
    const line = document.getElementById("meta_content");
    const button = line?.lastElementChild;
    if (!button?.classList.contains("himind-save-button")) return verdict(false, { last: button?.outerHTML.slice(0, 160) });
    const time = document.getElementById("publish_time");
    const text = time.getBoundingClientRect();
    const icon = button.querySelector("svg").getBoundingClientRect();
    const rhythm = text.left - document.getElementById("profileBt").getBoundingClientRect().right;
    const height = line.getBoundingClientRect().height;
    button.style.display = "none";
    const without = line.getBoundingClientRect().height;
    button.style.display = "";
    const gap = icon.left - text.right;
    const middle = (icon.top + icon.bottom) / 2 - (text.top + text.bottom) / 2;
    const ok = Math.abs(gap - rhythm) < 0.01 && Math.abs(middle) < 0.01 && height === without && icon.width === 20;
    return verdict(ok, { gap, rhythm, middle, height, without, icon: icon.width });
  }

  /**
   * 短文、小绿书：保存按钮跟在正文后面时间那一行（「上海 13小时前 已修改」）最后一项有字的后面（2026-12-15 用户在小样里选的）：
   * 图标离前面的字和这一行各项之间一样远，图标和字的中线对齐，这一行不因为它变高；微信重画了这一行，按钮照样在
   */
  function sharePlaced() {
    const line = document.getElementById("publish_time")?.closest(".rich_media_meta_area_extra");
    const button = line?.querySelector(":scope > .himind-save-button");
    if (!button) return verdict(false, { drawn: window.fakeShareDrawn, line: line?.outerHTML.slice(0, 300) });
    const items = [...line.children].filter((item) => item.classList.contains("rich_media_meta") && item.textContent.trim());
    const textOf = (element) => {
      const range = document.createRange();
      range.selectNodeContents(element);
      return range.getBoundingClientRect();
    };
    const text = textOf(items.at(-1));
    const rhythm = textOf(items[1]).left - textOf(items[0]).right;
    const icon = button.querySelector("svg").getBoundingClientRect();
    const height = line.getBoundingClientRect().height;
    button.style.display = "none";
    const without = line.getBoundingClientRect().height;
    button.style.display = "";
    const gap = icon.left - text.right;
    const middle = (icon.top + icon.bottom) / 2 - (text.top + text.bottom) / 2;
    const ok = button.previousElementSibling === items.at(-1) && window.fakeShareDrawn === 2 && Math.abs(gap - rhythm) < 0.01
      && Math.abs(middle) < 0.01 && height === without && icon.width === 20;
    // 没过时多印屏幕倍数、图标和字各自的上下边、字用的哪种字体（云端检查第 02 张：云端上 middle 是 -0.5，本机是 0）
    const font = getComputedStyle(items.at(-1)).fontFamily;
    return verdict(ok, { after: button.previousElementSibling?.textContent, drawn: window.fakeShareDrawn, gap, rhythm, middle, height, without,
      dpr: devicePixelRatio, icon: [icon.top, icon.bottom], text: [text.top, text.bottom], font });
  }

  /** 卡片的隐藏层一起存（自己的样式、套着的一层都在，图补成 https）；小部件记下宽度；视频封面换成 https；外部框去掉 */
  function widgets(read) {
    const doc = parse(read);
    const card = doc.querySelector("mp-common-videosnap");
    const shadow = inside(card?.querySelector(":scope > template[shadowrootmode=open]"));
    const inner = inside(shadow?.querySelector("mp-inner > template[shadowrootmode=open]"))?.querySelector("b.inner");
    const video = doc.querySelector("span.video_iframe");
    const ok = !!shadow && (shadow.querySelector("style")?.textContent || "").includes(".card > span")
      && shadow.querySelector("img")?.getAttribute("src") === "https://wx.qlogo.cn/fake/head.jpg" && !!inner
      && card.getAttribute("data-himind-width") === "320" && video?.getAttribute("data-himind-width") === "300"
      && video.querySelector("video")?.getAttribute("poster") === "https://mmbiz.qpic.cn/fake/poster.jpg" && !doc.querySelector("iframe");
    return ok ? true : (card ? card.outerHTML.slice(0, 400) : "no card");
  }

  /** 提示条还在网页上的时候再整理一遍：原版里也没有插件自己的东西（提示条、它的按钮和样式） */
  function toastGone(read) {
    const doc = parse(read);
    const live = !!document.getElementById("himind-toast");
    const own = !!doc.querySelector('[id^="himind-"], [class^="himind-"]');
    return verdict(live && !own, { live, own });
  }

  globalThis.HimindWechatChecks = Object.freeze({ fields, xhtml, images, clean, outer, widgets, placed, sharePlaced, toastGone });
})();
