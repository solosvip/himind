(() => {
  "use strict";

  // 公众号文章：把从文章页读到的（读文章页.js 读的）拼成交给 himind 的那一包（公众号这条线第 02 张）。这里不碰网页，只管拼。
  // 编号、发布时间这些照页面脚本的原文读（不运行页面的脚本）：
  //   文章编号 var biz / mid / idx / sn（长链接打开的，地址里也有）；发布时间 var ct（秒数，不读页面上显示的字）；类型 var item_show_type；
  //   封面 var msg_cdn_url（没有再用页面上的 og:image）；头像 var round_head_img；原创 var copyright_stat 是 1 或页面上有「原创」标；
  //   公众号名照页面上的 #js_name；2026-12 的真短文、小绿书页面上没有它，头像、编号也不写 var，都从 cgiDataNew 那一层取（第 08 张）；
  //   付费文章 var isPaySubscribe 是 1，没写 var isPaid 是 1 的是没买、只看得到试读部分（第 07 张）。
  // 交出去的 raw 见后台 WechatArticle（app/Sources/Agent/Collect/WechatArticle.swift），两边的检查用同一套假文章。
  const protocol = globalThis.HimindProtocol;
  // 短文的字在哪、没标题时用什么（短文.js，第 08 张）
  const textPost = globalThis.HimindWechatTextPost;
  // 小绿书的图和字在哪（小绿书.js，第 08 张）
  const pictureShare = globalThis.HimindWechatPictures;
  // 读页面脚本的原文（页面脚本.js）
  const { cgiValue, scriptValue } = globalThis.HimindWechatScript;
  const SOURCE = "wechat";
  // 普通图文、小绿书、短文；别的类型（视频、音频这些）有正文区的照普通图文存
  const TYPES = Object.freeze({ 0: "article", 8: "picture", 10: "text" });
  // 存好的提示里怎么叫它
  const WORDS = Object.freeze({ article: "文章", picture: "小绿书", text: "短文" });
  const TEXT = Object.freeze({
    noId: "没找到这篇文章的编号，请刷新页面后重试",
    noTitle: "没找到文章标题，请刷新页面后重试",
    noAccount: "没找到公众号名，请刷新页面后重试",
    noBody: "没找到文章正文，请刷新页面后重试",
    noTime: "没找到文章的发布时间，微信页面可能已改版，请更新插件后重试",
    noPictures: "没找到小绿书的图片，请刷新页面后重试",
    noText: "没找到这条短文的文字，请刷新页面后重试",
    unknownType: "这种公众号内容暂时还存不了",
    // 被删、违规、暂时看不了：后面接微信的原话（第 07 张）
    notArticle: "此页面不是可保存的文章",
    // 验证页：不想办法绕，请用户自己验证
    verify: "微信要求先完成验证，请在页面上完成验证后再保存",
  });
  // 微信写的那一句最多照抄这么多个字
  const NOTICE_LENGTH = 40;
  // 和后台认的一样（WechatArticle）
  const ID = Object.freeze({ biz: /^[A-Za-z0-9+/]{2,64}={0,2}$/, mid: /^\d{1,20}$/, idx: /^\d{1,3}$/ });

  // ---------- 地址 ----------

  // 微信的图片、文章地址页面上常写成 http://，himind 不下载不加密的地址（macOS 拦着），这几个网站都有 https，换过去
  const WECHAT_HTTP = /^http:\/\/((?:[a-z0-9-]+\.)*(?:qpic\.cn|qlogo\.cn)|mp\.weixin\.qq\.com)(?=[/:?#]|$)/i;

  /** 是 http(s) 网址就回它（微信的换成 https），不是回空的 */
  function webUrl(value) {
    const text = String(value || "").trim();
    return /^https?:\/\//i.test(text) ? text.replace(WECHAT_HTTP, "https://$1") : "";
  }

  // 文章地址只留认文章的这几项：微信电脑版点「在浏览器打开」的地址带着登录凭据（key、pass_ticket、uin），不能交出去、存进资料库
  const ARTICLE_PARAMS = ["__biz", "mid", "idx", "sn"];
  function articleUrl(value) {
    const text = webUrl(value);
    if (!text) return "";
    try {
      const url = new URL(text);
      const kept = new URLSearchParams();
      for (const name of ARTICLE_PARAMS) if (url.searchParams.has(name)) kept.set(name, url.searchParams.get(name));
      url.search = kept.toString();
      url.hash = "";
      return url.toString();
    } catch {
      return "";
    }
  }

  // ---------- 拼成交出去的那一包 ----------

  /** 小绿书的图：地址换成 https，不是网址的去掉 */
  const picturesOf = (scripts) =>
    pictureShare.pictures(scripts).map((picture) => ({ ...picture, url: webUrl(picture.url) })).filter((picture) => picture.url);

  /** 文章编号四件：页面脚本里的优先，没有再看地址（长链接打开的，地址里也有）；biz、mid、idx 认不出的回空的 */
  function articleIds(scripts, query) {
    const value = (name, param) => scriptValue(scripts, name) || (query.get(param) || "").trim();
    const biz = value("biz", "__biz");
    const mid = value("mid", "mid");
    const idx = value("idx", "idx");
    if (!ID.biz.test(biz) || !ID.mid.test(mid) || !ID.idx.test(idx)) return null;
    return { biz, mid, idx, sn: value("sn", "sn"), key: `${biz}_${mid}_${idx}` };
  }

  const parseUrl = (value) => {
    try {
      return new URL(value);
    } catch {
      return null;
    }
  };

  /**
   * 这一页是哪一篇（公众号编号_消息编号_第几篇，和保存时交出去的编号一样）：保存按钮一出来就要问 himind 存过没有，
   * 只看地址和页面脚本，不整理整页。认不出回空的
   */
  function articleKey({ url, scripts }) {
    return articleIds(scripts || [], parseUrl(url)?.searchParams ?? new URLSearchParams())?.key || "";
  }

  const oneLine = (value) => String(value || "").replace(/\s+/g, " ").trim();
  /** 页面脚本里的一项：先认 var、window. 的写法，没有再看 cgiDataNew 那一层（2026-12 的真短文、小绿书只写在那里） */
  const pageValue = (scripts, name) => scriptValue(scripts, name) || cgiValue(scripts, name);
  /** 摘要：真小绿书的 description 里换行直接写成「\x0a」这样的字，换回来再并成一行 */
  const summaryOf = (text) => oneLine(String(text || "").replace(/\\x([0-9a-fA-F]{2})/g, (_, code) => String.fromCharCode(parseInt(code, 16))));

  /** 短文、小绿书（只看页面脚本里的类型，页面上那一块可能还没画出来）：保存按钮放哪靠它定 */
  const isShare = (scripts) => ["picture", "text"].includes(TYPES[scriptValue(scripts || [], "item_show_type")]);

  /**
   * 微信的验证页：地址是验证页的，或者没有正文、有「去验证」按钮或验证用的脚本（微信自己的浏览器里打开的那种没有「环境异常」几个字，
   * 照脚本认）。有正文的文章页不算，免得正常文章的脚本里碰巧有一样的字样就存不了
   */
  function verifying(page, path, whole) {
    if (/^\/mp\/(?:wappoc_appmsgcaptcha|captcha)\b/.test(path)) return true;
    if (whole.trim()) return false;
    return Boolean(page.verifyButton) || (page.scripts || []).some((text) => /secitptpage|poc_token/.test(text));
  }

  /** 被删、违规、暂时看不了：照抄微信写的那一句，太长的截断 */
  function noticeText(notice) {
    const text = oneLine(notice);
    return [...text].length > NOTICE_LENGTH ? [...text].slice(0, NOTICE_LENGTH).join("") + "…" : text;
  }

  /**
   * page：从这一页读到的（读文章页.js 的 readDocument 读的，检查里直接给）——url、scripts（页面脚本的原文）、title、account、author、
   * summary、cover、shortLink、originalMark（有没有「原创」标）、page（剥掉外层的整页，XHTML，整页.js 做的；没有正文区是空的，
   * 短文只有样式、body 是空的）、text（短文的字，#js_text_desc 里的，分行照页面上的）、
   * notice、verifyButton（不是文章的页上微信写的那一句、有没有「去验证」按钮）。
   * 拿得到就回 { key, url, raw }，缺了要紧的几样回 { problem }。
   */
  function fromPage(page) {
    const scripts = page.scripts || [];
    const address = parseUrl(page.url);
    const whole = String(page.page || "");
    // 先认不是文章的页：验证页、被删违规这些。不然缺编号、缺标题，提示「请刷新页面后重试」，刷新也没用
    if (verifying(page, address?.pathname || "", whole)) return { problem: TEXT.verify };
    const notice = noticeText(page.notice);
    if (notice && !whole.trim()) return { problem: `${TEXT.notArticle}，微信提示「${notice}」` };
    const type = TYPES[scriptValue(scripts, "item_show_type") || "0"] || (whole.trim() ? "article" : "");
    if (!type) return { problem: TEXT.unknownType };
    // 短文、小绿书没有正文区（第 08 张）：短文的字另外取，原版由后台照普通图文的样子写；小绿书取图和字，后台不写原版
    const text = type === "text" ? textPost.text(page) : type === "picture" ? pictureShare.text(page) : "";
    if (type === "text" && !text) return { problem: TEXT.noText };
    const pictures = type === "picture" ? picturesOf(scripts) : [];
    if (type === "picture" && !pictures.length) return { problem: TEXT.noPictures };
    const ids = articleIds(scripts, address?.searchParams ?? new URLSearchParams());
    if (!ids) return { problem: TEXT.noId };
    const { biz, mid, idx, sn, key } = ids;
    // 短文没有标题，网页标题是整段字（开源项目 RSSHub 照 og:title 取的就是它）：用第一行。小绿书可以没写标题：用第一行字，字也没有叫「小绿书」
    const title = type === "text" ? textPost.title(text)
      : type === "picture" ? oneLine(page.title) || scriptValue(scripts, "msg_title") || textPost.title(text) || WORDS.picture
      : oneLine(page.title);
    if (!title) return { problem: TEXT.noTitle };
    const account = oneLine(page.account) || oneLine(pageValue(scripts, "nick_name"));
    if (!account) return { problem: TEXT.noAccount };
    if (type === "article" && !whole.trim()) return { problem: TEXT.noBody };
    const published = Number(scriptValue(scripts, "ct"));
    if (!Number.isSafeInteger(published) || published <= 0) return { problem: TEXT.noTime };
    const fallback = `https://mp.weixin.qq.com/s?${new URLSearchParams({ __biz: biz, mid, idx, ...(sn ? { sn } : {}) })}`;
    const url = articleUrl(page.shortLink) || articleUrl(scriptValue(scripts, "msg_link")) || fallback;
    const trial = scriptValue(scripts, "isPaySubscribe") === "1" && scriptValue(scripts, "isPaid") !== "1";
    const raw = {
      type,
      biz,
      mid,
      idx,
      sn,
      title,
      summary: summaryOf(page.summary),
      account: {
        name: account,
        avatar: webUrl(pageValue(scripts, "round_head_img")) || webUrl(pageValue(scripts, "ori_head_img_url")),
        user_name: pageValue(scripts, "user_name"),
        alias: pageValue(scripts, "alias"),
      },
      author: oneLine(page.author),
      published,
      url,
      cover: webUrl(scriptValue(scripts, "msg_cdn_url")) || webUrl(page.cover) || pictures[0]?.url || "",
      original: scriptValue(scripts, "copyright_stat") === "1" || Boolean(page.originalMark),
      page: whole,
      // 短文、小绿书的字（普通图文不写这一项；小绿书没写字的也不写）
      ...(text ? { text } : {}),
      // 小绿书的图（别的不写这一项）
      ...(pictures.length ? { pictures } : {}),
      // 付费文章没买：交过去的只是试读部分（普通文章不写这一项，和后台的假文章一样）
      ...(trial ? { trial: true } : {}),
    };
    return { key, url, raw };
  }

  /** 点保存（或自动存）时交给保存流程的：编号、成员、请求体、成功时的提示；缺东西只回 problem */
  function prepare(page, action, capturedAt) {
    const found = fromPage(page);
    if (found.problem) return { problem: found.problem };
    return {
      key: found.key,
      memberIds: [found.key],
      payload: protocol.makeCollect({
        source: SOURCE,
        kind: "article",
        action,
        pageUrl: articleUrl(page.url),
        rootId: found.key,
        rootUrl: found.url,
        raw: found.raw,
        capturedAt,
      }),
      savedText: `已保存「${found.raw.account.name}」的${WORDS[found.raw.type]}${found.raw.trial ? "（付费文章，仅保存了试读部分）" : ""}`,
      updatedText: "已重新抓取这篇文章",
    };
  }

  globalThis.HimindWechatArticle = Object.freeze({
    SOURCE,
    TEXT,
    articleKey,
    isShare,
    articleUrl,
    fromPage,
    prepare,
    webUrl,
  });
})();
