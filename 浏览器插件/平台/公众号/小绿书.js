(() => {
  "use strict";

  // 公众号小绿书（图片分享，页面脚本里 item_show_type 是 8；公众号这条线第 08 张）：没有正文区，后台不写原版，照图文的详情显示。
  // 图在页面脚本的 picture_page_info_list 里（window.picture_page_info_list = [{ cdn_url: '…', width: '1080' * 1, … }].slice(0, 20)，
  // 也可能写成 cgiDataNew 里的 picture_page_info_list: [...]）：每张取它自己那一层的 cdn_url、width、height，里面套着的（水印这些）不算。
  // 字在 #js_image_desc（读页面时取，见 读文章页.js），没有再看页面脚本里 __QMTPL_SSR_DATA__ 的 desc。
  // 位置照开源项目 wechat-article-exporter、RSSHub、edgeever 的读法，没亲眼核对过真页面，和用户一起拿真页面测时确认。
  const { after, field, flat, objects } = globalThis.HimindWechatScript;
  const { tidy } = globalThis.HimindWechatTextPost;

  /** 图：[{ url, width, height }]，照页面上的先后；宽高没写的是 0（后台照小绿书常见的 3:4 排） */
  function pictures(scripts) {
    const list = after(scripts, "picture_page_info_list", "[");
    if (!list) return [];
    return objects(list.text, list.at).map((object) => ({
      url: field(object, "cdn_url"),
      width: Number(field(object, "width")) || 0,
      height: Number(field(object, "height")) || 0,
    }));
  }

  /** 字：读页面时取到的（page.text），没有再看页面脚本里的 __QMTPL_SSR_DATA__.desc；分段照原样 */
  function text(page) {
    const shown = tidy(page.text);
    if (shown) return shown;
    const data = after(page.scripts || [], "__QMTPL_SSR_DATA__", "{");
    const object = data && flat(data.text, data.at);
    return object ? tidy(field(object.content, "desc")) : "";
  }

  globalThis.HimindWechatPictures = Object.freeze({ pictures, text });
})();
