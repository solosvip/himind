(() => {
  "use strict";

  // 公众号文章页的保存按钮：放在标题下面那一行（原创 · 署名 · 公众号名 · 时间）的最后，当成这一行的最后一项
  // （公众号这条线第 02 张；放哪是 2026-12-05 用户在小样里定的，见第 12 张）。
  // 只管「放在哪、给哪篇」；按钮外观和排在一行字里的摆法在 通用/保存按钮.js，保存流程在 通用/保存流程.js，
  // 读页面、拼请求在 读文章页.js 和 文章数据.js。
  // 打开页面时只读编号，问 himind 存过没有（存过的直接蓝勾）；点了才整理整页。用户正看的网页除了多一个按钮，一点不动。
  // himind 设置里开着「公众号自动保存」（第 05 张）：按钮放好就存，不用点、不等滚动和图片——图的真实地址打开时就在页面里。
  // 按钮照样放：自动存的时候跟着转圈、变蓝勾，存好以后还能点它重新抓取。
  // 短文、小绿书（第 08 张）没有这一行：放在正文后面时间那一行（「上海 13小时前 已修改」）的最后——2026-12-15 拿用户给的
  // 两篇真页面核对、用户在小样里选的。那一行（连同字）是微信的脚本在页面读完以后才画的，还会重画：等它出来再放，重画了放回去。
  // 都没有的页（被删、违规、验证页）不放按钮。
  const article = globalThis.HimindWechatArticle;
  const page = globalThis.HimindWechatPage;
  const LINE_ID = "meta_content";
  // 短文、小绿书时间那一行：#publish_time 外面那一层（小绿书的时间还多套一层 span）。按钮跟在最后一项有字的后面：
  // 后面还挂着读屏用的逗号、空着的修改时间，微信让最后一项右边不空，跟在空的那项后面会离字多出 8px
  const TIME_ID = "publish_time";
  const SHARE_LINE = ".rich_media_meta_area_extra";
  const SHARE_ITEM = "rich_media_meta";
  // 编号认不出时按钮照放：点了说清楚「没找到这篇文章的编号」，不悄悄地没有按钮
  const UNKNOWN = "unknown";

  function install() {
    const opened = page.readScripts(document, location.href);
    const share = article.isShare(opened.scripts);
    const lineOf = () => document.getElementById(LINE_ID) || (share ? document.getElementById(TIME_ID)?.closest(SHARE_LINE) : null);
    const first = lineOf();
    if (first ? globalThis.HimindSaveButton.childOf(first) : !share) return;
    const flow = globalThis.HimindSaveFlow.create({
      source: article.SOURCE,
      keyOf: (id) => id,
      prepare: (_id, action) => article.prepare(page.readDocument(document, location.href), action),
      // 问存过没有时带上这一页的地址（只留认文章的几项，登录凭据去掉）：早就存过的，himind 照它划掉手机发来的名单里这一篇（第 09 张）
      pageUrl: () => article.articleUrl(location.href),
    });
    const key = article.articleKey(opened) || UNKNOWN;
    const button = flow.makeButton(key, { inline: share ? "share" : true });
    // 短文、小绿书：跟在最后一项有字的后面
    const anchorOf = (line) => [...line.children].filter((item) => item.classList.contains(SHARE_ITEM) && item.textContent.trim()).at(-1);
    let placed = false;
    // 放好；第一次放上才开始自动存（存的时候按钮跟着转圈）
    const place = () => {
      const line = lineOf();
      if (!line) return;
      const anchor = share ? anchorOf(line) : null;
      if (anchor ? anchor.nextElementSibling === button : line.lastElementChild === button) return;
      // 普通文章放在最后：各项之间隔着空白，跟在最后的空白后面，离字才和各项之间一样多出那半像素字距
      if (anchor) anchor.after(button);
      else line.append(button);
      if (!placed) flow.autoSave(button);
      placed = true;
    };
    place();
    // 普通文章：微信自己的脚本可能晚一点往这一行里再加项（它的样式表里有 AI 摘要、「不喜欢」这些），加在按钮后面、或把按钮挤掉了，挪回最后。
    // 短文、小绿书：时间那一行整个是后画的、会重画，看整页
    new MutationObserver(place).observe(share ? document.body : first, { childList: true, subtree: share });
  }

  install();
})();
