(() => {
  "use strict";

  // 公众号短文（只有文字的那种，页面脚本里 item_show_type 是 10；公众号这条线第 08 张）：没有正文区，原版由后台照普通图文的样子写。
  // 字在哪：#js_text_desc（页面脚本填进去的，用户正看着的网页里已经有了，读页面时取，见 读文章页.js）；没有再看页面脚本里的
  // TextContentNoEncode、ContentNoEncode（写成 window.a_value_which_never_exists || '字'）。位置照开源项目 wechat-article-exporter 的读法，
  // 没亲眼核对过真页面，和用户一起拿真页面测时确认。短文没有标题，用第一行字。
  const NAMES = ["TextContentNoEncode", "ContentNoEncode"];
  // 标题最多取第一行的这么多个字
  const TITLE_LENGTH = 40;

  /** 去掉每行首尾的空白和前后的空行，中间的空行留着（短文里分段靠它） */
  function tidy(text) {
    const lines = String(text || "").replace(/\r\n?/g, "\n").split("\n").map((line) => line.trim());
    while (lines.length && !lines[0]) lines.shift();
    while (lines.length && !lines.at(-1)) lines.pop();
    return lines.join("\n");
  }

  const { scriptValue } = globalThis.HimindWechatScript;

  /** 短文的字：读页面时取到的（page.text），没有再看页面脚本 */
  function text(page) {
    for (const value of [page.text, ...NAMES.map((name) => scriptValue(page.scripts || [], name))]) {
      const lines = tidy(value);
      if (lines) return lines;
    }
    return "";
  }

  /** 标题：第一行字（太长截断） */
  function title(text) {
    const first = text.split("\n")[0] || "";
    return first.length > TITLE_LENGTH ? `${first.slice(0, TITLE_LENGTH)}…` : first; // 省略号例外：截断的长文
  }

  globalThis.HimindWechatTextPost = Object.freeze({ text, title, tidy });
})();
