// 照真公众号文章页的结构（2026-12-02 用两篇真文章核对过：标题、公众号名、署名、正文区、懒加载的图、页面脚本里的 var biz 这些）
// 编出来的假文章，内容全是虚构的。单元测试和仿公众号页面共用这一份；真文章样本只在本机临时目录看，不进仓库。
// 后台的检查用同一套字段（app/Tests/AgentTests/Support/FakeWechat.swift）：插件从这一页读出来交过去的，除了正文，和后台的假文章一样。

export const biz = "MzkxMjM0NTY3OA==";
export const shortLink = "https://mp.weixin.qq.com/s/FakeShortLink01";
/** 2026-12-02 10:00 北京时间 */
export const published = 1796176800;

/**
 * 页面脚本里的那几行 var（真页面就是这么写的：先空后值的「"" || "值"」、地址里的 & 写成 \x26amp;）；
 * 另外夹着一行注释掉的旧编号、一句先声明成空的，读的时候都不能当真。
 * 选项：mid、idx、type（item_show_type）、original（copyright_stat 是不是 1）、ct（发布时间，写 null 就没有这一行）、
 * paid（付费文章：写成 isPaid 的值，"1" 是买过了，"" "0" 是没买、只看得到试读部分；null 是普通文章，没有这两行）。
 * account 写 "cgi"：头像、编号不写 var，公众号名、头像、编号只写在 cgiDataNew 那一层（2026-12-15 两篇真短文、小绿书就是这样）。
 */
export function pageScript({ mid = "2247480001", idx = "1", type = "0", original = true, ct = String(published), withBiz = true,
  paid = null, account = "var" } = {}) {
  const lines = [
    `// var biz = "T2xkQml6";`,
    `var biz = "";`,
    withBiz ? `var biz = "" || "${biz}";` : `var biz = "" || "";`,
    `var sn = "0123456789abcdef" || "";`,
    `var mid = "${mid}" || "" || "";`,
    `var idx = "${idx}" || "" || "";`,
    `var msg_cdn_url = "http://mmbiz.qpic.cn/fake/cover.jpg";`,
    `var msg_link = "http://mp.weixin.qq.com/s?__biz=${biz}\\x26amp;mid=${mid}\\x26amp;idx=${idx}\\x26amp;sn=0123456789abcdef#rd";`,
    ...(account === "var" ? [`var round_head_img = "http://mmbiz.qpic.cn/fake/avatar.png";`, `var user_name = "gh_fake000001";`] : []),
    `var alias = "fakeaccount" || "";`,
    `var copyright_stat = "${original ? 1 : 0}";`,
    `var item_show_type = "${type}";`,
    `var msg_title = '虚构的公众号文章'.html(false);`,
  ];
  if (ct !== null) lines.push(`var ct = "${ct}";`);
  // 付费文章（2026-04 一篇买过的真文章页上的写法，见公众号这条线第 07 张）
  if (paid !== null) lines.push(`var isPaySubscribe = '1' * 1;`, `var isPaid = '${paid}' * 1;`);
  if (account === "cgi") lines.push(accountCgi);
  return lines.join("\n    ");
}

/** 真短文、小绿书里那一层的样子：套在里面的（相关文章这些）也有 nick_name，不能当成这一篇的 */
const accountCgi = `window.cgiDataNew = { base_resp: { ret: '0' * 1, errmsg: 'ok' }, related: [{ nick_name: '别的公众号', user_name: 'gh_other' }],
      user_name: 'gh_fake000001', nick_name: '虚构公众号', round_head_img: 'http://mmbiz.qpic.cn/fake/avatar.png', item_show_type: '0' * 1 };`;

/**
 * 短文、小绿书的字和正文后面时间那一行：真页面上是微信的脚本在页面读完以后画的（2026-12-15 拿用户给的两篇真页面核对：
 * 原始网页里没有 #js_text_desc、#js_image_desc、.rich_media_meta_area_extra），过一会儿还整个重画一回（画了几回记在 fakeShareDrawn）。
 * 照两篇真页面抄：小绿书的时间多套一层 span，后面挂着读屏用的逗号和一个空的修改时间；短文的修改时间藏着，后面是「已修改」。
 * shown 写 false 时字那一块是空的（看插件从页面脚本里取）。
 */
function shareDrawing({ id, className, lines, shown, time, nested }) {
  const item = `class="rich_media_meta rich_media_meta_text"`;
  const timeSpan = nested
    ? `<span aria-hidden="true" ${item}><span id="publish_time">${time}</span></span><span class="weui-hidden_abs">,</span>`
      + `<span id="modify_time" aria-hidden="true" ${item}></span>`
    : `<span id="publish_time" ${item}>${time}</span><span id="modify_time" aria-hidden="true" ${item} style="display: none;">2026年12月15日</span>`
      + `<span aria-hidden="true" ${item}><div class="claim_source_type_text"><span>已修改</span></div></span>`;
  const drawn = `<p id="${id}" class="${className}">${shown ? lines.join("<br>") : ""}</p>`
    + `<div class="rich_media_meta_list rich_media_meta_list_combine"><div class="rich_media_meta_area_extra">`
    + `<span id="js_ip_wording_wrp" ${item}><span id="js_ip_wording">上海</span></span><span class="weui-hidden_abs">,</span>${timeSpan}<!----></div></div>`;
  return `<div id="js_share_drawn"></div>
  <script type="text/javascript">
    (() => {
      const draw = () => {
        document.getElementById("js_share_drawn").innerHTML = ${JSON.stringify(drawn)};
        window.fakeShareDrawn = (window.fakeShareDrawn || 0) + 1;
      };
      setTimeout(draw, 300);
      setTimeout(draw, 900);
    })();
  </script>`;
}

/**
 * 正文区：编辑器写的样式、懒加载的图（只有 data-src）、写成 http 的图、当背景的图、SVG 里的图、带点击事件的、夹带的脚本，
 * Word 粘过来的 <o:p>、乱写的属性名、夹着的退格符（XML 认不了），正文字里写着的 http 微信地址（字不能改）
 */
export const body = `
  <section style="font-size: 15px; color: rgb(62, 62, 62);">
    <p style="text-align: center;"><span style="color: rgb(255, 104, 39);">第一段讲<strong>重点</strong>。</span></p>
    <p><img class="rich_pages wxw-img" data-src="https://mmbiz.qpic.cn/fake/body-1.jpg" data-ratio="0.5" data-w="1080" data-type="jpeg"></p>
    <p><img src="http://mmbiz.qpic.cn/fake/body-2.jpg"></p>
    <section data-lazy-bgimg="https://mmbiz.qpic.cn/fake/bg-lazy.png" style="padding: 8px;"><p>懒加载的背景上的字</p></section>
    <section style="background-image: url(&quot;https://mmbiz.qpic.cn/fake/bg.png&quot;);"><p onclick="alert(1)">压在背景上的字</p></section>
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"><image href="https://mmbiz.qpic.cn/fake/svg.png"></image></svg>
    <h2>小标题</h2>
    <p>第二段有<a href="https://example.com/more">链接</a>&nbsp;和不换行空格。</p>
    <p data-x@y="1">Word 粘来的<o:p>一段</o:p>，夹着退格\u0008的字，提到 http://mmbiz.qpic.cn/text 这个地址。</p>
    <script>window.injected = true;</script>
    <section class="channels_iframe_wrp"><mp-common-videosnap class="js_uneditable" data-pluginname="mpvideosnap"></mp-common-videosnap></section>
    <span class="video_iframe rich_pages" style="display: block; width: 300px !important; height: 169px !important;">
      <video poster="http://mmbiz.qpic.cn/fake/poster.jpg" style="width: 300px; height: 169px;"></video><button type="button" class="mid_play_box">播放</button>
      <span class="mid_opr" style="display: none;"><span>已关注</span><span>重播</span><span>分享</span><span>赞</span></span>
    </span>
    <iframe class="vote_iframe" data-src="https://mp.weixin.qq.com/fake/vote"></iframe>
  </section>`;

/**
 * 卡片的隐藏层：真页面上微信的脚本给视频号这类自定义标签挂上隐藏层（shadow DOM），里面有自己的样式、写死宽度的卡片，
 * 卡片里还能再套一层；这里照样挂（图写成省掉协议的，插件要补成 https）
 */
const widgetScript = `
    const card = document.querySelector("mp-common-videosnap").attachShadow({ mode: "open" });
    card.innerHTML = '<style>.card > span { color: rgb(1, 2, 3); }</style>'
      + '<div class="card" style="width: 280px;"><img src="//wx.qlogo.cn/fake/head.jpg"><span>视频号卡片</span><mp-inner></mp-inner></div>';
    card.querySelector("mp-inner").attachShadow({ mode: "open" }).innerHTML = '<b class="inner">套着的一层</b>';`;

/** 一整页：照真页面的骨架（正文区原始状态带着 visibility: hidden，要页面脚本显示出来）。checkScripts 是检查要装进页面的脚本地址 */
export function articlePage({ title = "虚构的公众号文章", account = "虚构公众号", author = "张三", withBody = true, script = pageScript(), checkScripts = [],
  bodyClass = "" } = {}) {
  return `<!doctype html>
<html><head><meta charset="utf-8">
  <script>
    // 检查用：页面只许从自己这里拿图（服务器回的安全规则），往外要的图都被拦下、记在这里，好核对插件整理正文时没去要图
    window.__blocked = [];
    document.addEventListener("securitypolicyviolation", (event) => window.__blocked.push(event.blockedURI));
  </script>
  <title>${title}</title>
  <meta property="og:title" content="${title}">
  <meta property="og:url" content="${shortLink}">
  <meta property="og:image" content="https://mmbiz.qpic.cn/fake/cover-og.jpg">
  <meta name="description" content="一句话摘要">
  <meta name="referrer" content="origin-when-cross-origin">
  <link rel="stylesheet" href="/wx.css">
  <link rel="icon" href="/favicon.ico">
  <style>.rich_media_title { font-size: 22px; } #js_content p > span { letter-spacing: 1px; } mp-common-videosnap { display: block; width: 320px; }</style>
  ${author ? `<meta name="author" content="${author}">` : ""}
</head><body id="activity-detail" class="zh_CN wx_wap_page${bodyClass ? ` ${bodyClass}` : ""}">
  <div id="js_article" class="rich_media">
  <div id="js_base_container" class="rich_media_inner">
  <div id="page-content" class="rich_media_area_primary">
  <div class="rich_media_area_primary_inner">
  <div id="img-content" class="rich_media_wrp">
    <h1 class="rich_media_title" id="activity-name">
      ${title}
    </h1>
    <div id="meta_content" class="rich_media_meta_list">
      <span id="copyright_logo" class="rich_media_meta icon_appmsg_tag appmsg_title_tag">原创</span>
      ${author ? `<span class="rich_media_meta rich_media_meta_text"><span id="js_author_name_text">${author}</span></span>` : ""}
      <span class="rich_media_meta rich_media_meta_nickname" id="profileBt"><a href="javascript:void(0);" id="js_name">
        ${account}
      </a></span>
      <span id="meta_content_hide_info"><em id="publish_time" class="rich_media_meta rich_media_meta_text">2026年12月2日 10:00</em></span>
    </div>
    <div id="js_novel_card" class="novel_card">外层：小说卡片</div>
    ${withBody ? `<div class="rich_media_content js_underline_content" id="js_content" style="visibility: hidden;">${body}</div>` : ""}
  </div>
  <div id="js_toobar3" class="rich_media_tool">外层：赞、分享、推荐、留言</div>
  </div>
  </div>
  <div id="js_pc_qr_code" class="qr_code_pc">外层：二维码</div>
  </div>
  </div>
  <div class="weui-dialog">外层：弹窗</div>
  <script type="text/javascript">
    // 真页面前面的脚本给字符串加了这个（标题那句用到）
    String.prototype.html = function html() { return String(this); };
    ${script}
    ${withBody ? widgetScript : ""}
  </script>
  ${checkScripts.map((src) => `<script src="${src}"></script>`).join("\n  ")}
</body></html>`;
}

/** 短文的字（两段，中间空一行）；短文是另一条消息，编号、短链接和文章不一样 */
export const textPost = "今天只说一件事：\n短文也能存进 himind。\n\n第二段 & 符号 <不是标签>。";
export const textPostMid = "2247480100";
export const textPostLink = "https://mp.weixin.qq.com/s/FakeTextPost01";

/**
 * 短文（只有文字，item_show_type 10；公众号这条线第 08 张）：照用户给的真短文（2026-12-15）——没有正文区、标题区和顶上
 * 公众号名那一栏，字在 #js_text_desc、后面跟着时间那一行，都是页面读完以后才画的（shareDrawing），页面脚本里另有一份
 * TextContentNoEncode；公众号名、头像只在 cgiDataNew 里。网页标题（og:title）是整段字。
 */
export function textPostPage({ shown = true, checkScripts = [] } = {}) {
  const inScript = textPost.replace(/\n/g, "\\x0a").replace(/&/g, "\\x26").replace(/</g, "\\x3c");
  const lines = textPost.split("\n").map((line) => line.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"));
  return `<!doctype html>
<html><head><meta charset="utf-8">
  <title></title>
  <meta property="og:title" content="${textPost.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/\n/g, "&#10;")}">
  <meta property="og:url" content="${textPostLink}">
  <link rel="stylesheet" href="/wx.css">
  <style>.share_text { font-size: 17px; }</style>
</head><body id="activity-detail" class="zh_CN wx_wap_page page_share_common page_share_text">
  <div id="js_article" class="rich_media share_content_page">
  <div class="rich_media_inner">
  <div id="page-content" class="rich_media_area_primary">
  <div class="rich_media_area_primary_inner">
  <div id="img-content" class="rich_media_wrp">
    ${shareDrawing({ id: "js_text_desc", className: "share_text", lines, shown, time: "13小时前", nested: false })}
  </div>
  <div id="js_toobar3" class="rich_media_tool">外层：赞、分享、推荐、留言</div>
  </div>
  </div>
  </div>
  </div>
  <script type="text/javascript">
    String.prototype.html = function html() { return String(this); };
    ${pageScript({ type: "10", mid: textPostMid, account: "cgi" })}
    var TextContentNoEncode = window.a_value_which_never_exists || '${inScript}';
  </script>
  ${checkScripts.map((src) => `<script src="${src}"></script>`).join("\n  ")}
</body></html>`;
}

/** 小绿书的字（两行，带一个 & 和尖括号）；小绿书是另一条消息，编号、短链接另有一套 */
export const pictureText = "周末去看海。\n第二行 & <好天气>。";
export const pictureMid = "2247480200";
export const pictureLink = "https://mp.weixin.qq.com/s/FakePicture01";
/** 插件交过去的图：第一张写着宽高，第二张没写（是 0）、地址写成 http（要换成 https）；每张里面套着的水印图不算 */
export const pictures = [
  { url: "https://mmbiz.qpic.cn/fake/pic-1.jpg", width: 1080, height: 1440 },
  { url: "https://mmbiz.qpic.cn/fake/pic-2.jpg", width: 0, height: 0 },
];

/** 页面脚本里小绿书的图那一段（照开源项目见过的写法：值写成 '1080' * 1，最后接 .slice(0, 20)；地址里夹着 ] 和 { 也不能断错） */
export function pictureScript({ form = "window" } = {}) {
  const list = `[
      { watermark_info: { cdn_url: 'https://mmbiz.qpic.cn/fake/mark.png', width: '10' * 1 },
        width: '1080' * 1, height: '1440' * 1, cdn_url: 'https://mmbiz.qpic.cn/fake/pic-1.jpg' },
      { "cdn_url": "http://mmbiz.qpic.cn/fake/pic-2.jpg", poi_info: [{ name: '海边]{' }] },
    ]`;
  return form === "window" ? `window.picture_page_info_list = ${list}.slice(0, 20);` : `window.cgiDataNew = { picture_page_info_list: ${list} };`;
}

/** 页面脚本里另一份小绿书的字（__QMTPL_SSR_DATA__ 的 desc，换行写成 \n，& 写成网页的 &amp;） */
export const pictureSsr = `window.__QMTPL_SSR_DATA__ = { title: '周末', desc: '周末去看海。\\n第二行 &amp; <好天气>。', items: [{ desc: '不是这个' }] };`;

/**
 * 小绿书（图片分享，item_show_type 8；公众号这条线第 08 张）：照用户给的真小绿书（2026-12-15）——没有正文区、标题区和顶上
 * 公众号名那一栏，图在页面脚本里（页面上的轮播由微信的脚本画，这里不画），字在 #js_image_desc、后面跟着时间那一行，
 * 都是页面读完以后才画的（shareDrawing）；公众号名、头像只在 cgiDataNew 里。网页标题是小绿书的标题。
 */
export function picturePage({ shown = true, checkScripts = [] } = {}) {
  const lines = pictureText.split("\n").map((line) => line.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"));
  return `<!doctype html>
<html><head><meta charset="utf-8">
  <title>周末</title>
  <meta property="og:title" content="周末">
  <meta property="og:url" content="${pictureLink}">
  <link rel="stylesheet" href="/wx.css">
</head><body id="activity-detail" class="zh_CN wx_wap_page page_share_common page_share_img">
  <div id="js_article" class="rich_media share_content_page">
  <div id="page-content" class="rich_media_area_primary">
    <div id="js_share_content_page_hd" class="share_content_page_hd"></div>
    ${shareDrawing({ id: "js_image_desc", className: "share_notice", lines, shown, time: "11月13日", nested: true })}
  </div>
  <div id="js_toobar3" class="rich_media_tool">外层：赞、分享、推荐、留言</div>
  </div>
  <script type="text/javascript">
    String.prototype.html = function html() { return String(this); };
    ${pageScript({ type: "8", mid: pictureMid, account: "cgi" })}
    ${pictureScript()}
    ${pictureSsr}
  </script>
  ${checkScripts.map((src) => `<script src="${src}"></script>`).join("\n  ")}
</body></html>`;
}

/**
 * 不是文章的页：文章被删、因违规看不了、暂时看不了，和微信的验证页（照开源项目存下的真页面的结构，2025-11～2026-10，
 * 见公众号这条线第 07 张）。没有正文区、标题区，只有微信写的一句话；地址和文章一样（验证页除外）。
 *   layout "msg"：.weui-msg 里的 .weui-msg__title（被删、违规）；"block"：.mesg-block（暂时看不了）；
 *   "verify"：验证页——「环境异常」、去验证的按钮、验证用的脚本（微信自己的浏览器里打开的那种没有「环境异常」几个字）。
 */
export function noticePage({ text = "该内容已被发布者删除", layout = "msg", checkScripts = [] } = {}) {
  const tips = '<p class="tips">由用户投诉并经平台审核，涉嫌过度营销、骚扰用户，查看<a href="javascript:;">对应规则</a></p>';
  const shown = {
    msg: `<div class="weui-msg"><div class="weui-msg__icon-area"><i class="weui-icon-warn weui-icon_msg"></i></div>
      <div class="weui-msg__text-area"><h2 class="weui-msg__title title">${text}</h2>${text.includes("违规") ? tips : ""}</div></div>`,
    block: `<div class="mesg-block"><p>${text}</p></div>`,
    verify: `<div class="weui-msg"><div class="weui-msg__text-area"><h2 class="weui-msg__title">${text}</h2>
      <p class="weui-msg__desc">当前环境异常，完成验证后即可继续访问。</p></div>
      <div class="weui-msg__opr-area"><a class="weui-btn weui-btn_primary" id="js_verify" href="javascript:;">去验证</a></div></div>
      <script>var PAGE_MID='mmbizwap:secitptpage/verify.html'; window.cgiData = { poc_token: "fake", target_url: "" };</script>`,
  }[layout];
  return `<!doctype html>
<html><head><meta charset="utf-8"><title>${layout === "block" ? text : ""}</title></head>
<body>
  ${shown}
  ${checkScripts.map((src) => `<script src="${src}"></script>`).join("\n  ")}
</body></html>`;
}

