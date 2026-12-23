(() => {
  "use strict";

  // 公众号文章页：读这一页已经有的东西，交给 文章数据.js 拼成收件请求（公众号这条线第 02 张）。只在 ISOLATED 运行，
  // 不向微信发任何请求、不替用户滚动或点击，用户正看的网页一点不动。取哪些、从哪取（2026-12-02 用两篇真文章核对过，微信改版会变）：
  //   标题 #activity-name（没有再看 og:title）；公众号名 #js_name；署名 meta[name=author]；摘要 meta[name=description]；
  //   封面 og:image（页面脚本里的 msg_cdn_url 优先，在 文章数据.js 里读）；短链接 og:url；有没有「原创」标 #copyright_logo；页面脚本的原文。
  //   整页（原版，内容.md 也从它的正文区转）：剥掉外层存下来，在 整页.js 里做。
  //   不是文章的页（被删、违规、暂时看不了、验证页；第 07 张，照开源项目存下的真页面核对）：没有正文区，微信写的那一句在
  //   .weui-msg__title 或 .mesg-block 里；验证页有「去验证」按钮 #js_verify。有正文区的不读这一句（文章页里也可能有一样样子的提示块）。
  const { snapshot } = globalThis.HimindWechatSnapshot;

  /** 短文的字（第 08 张）：换行照页面上的（<br>、段落、块各起一行），没有这一块是空的 */
  function linesOf(element) {
    if (!element) return "";
    const copy = element.cloneNode(true);
    for (const br of copy.querySelectorAll("br")) br.replaceWith("\n");
    for (const block of copy.querySelectorAll("p, div, section")) block.append("\n");
    return copy.textContent || "";
  }

  const scriptsOf = (doc) => [...doc.querySelectorAll("script:not([src])")].map((script) => script.textContent || "");

  /** 只读认这一篇要的那两样（地址、页面脚本的原文），不整理整页：交给 文章数据.js 的 articleKey，保存按钮一出来就问 himind 存过没有 */
  function readScripts(doc, url) {
    return { url, scripts: scriptsOf(doc) };
  }

  function readDocument(doc, url) {
    const meta = (selector) => doc.querySelector(selector)?.getAttribute("content") || "";
    return {
      url,
      scripts: scriptsOf(doc),
      title: doc.getElementById("activity-name")?.textContent || meta('meta[property="og:title"]'),
      account: doc.getElementById("js_name")?.textContent || "",
      author: meta('meta[name="author"]'),
      summary: meta('meta[name="description"]') || meta('meta[property="og:description"]'),
      cover: meta('meta[property="og:image"]'),
      shortLink: meta('meta[property="og:url"]'),
      originalMark: (doc.getElementById("copyright_logo")?.textContent || "").includes("原创"),
      page: snapshot(doc),
      text: linesOf(doc.getElementById("js_text_desc") || doc.getElementById("js_image_desc")),
      notice: doc.getElementById("js_content") ? "" : doc.querySelector(".weui-msg__title, .mesg-block")?.textContent || "",
      verifyButton: !doc.getElementById("js_content") && !!doc.getElementById("js_verify"),
    };
  }

  globalThis.HimindWechatPage = Object.freeze({ readDocument, readScripts });
})();
