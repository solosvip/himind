import assert from "node:assert/strict";
import test from "node:test";
import * as wechat from "./仿公众号数据.mjs";
import { load, plain } from "./vm装载.mjs";

// 公众号文章页（公众号这条线第 02 张）：读页面那一半（读文章页.js）要用网页，在真浏览器里查（跑检查.sh）；这里查拼包（文章数据.js）。
// 每条断言后面的话说明它防的是什么问题。

const SCRIPTS = ["通用/协议.js", "平台/公众号/页面脚本.js", "平台/公众号/短文.js", "平台/公众号/小绿书.js", "平台/公众号/文章数据.js"];
const article = () => load(SCRIPTS, { URL, URLSearchParams }).HimindWechatArticle;
const whole = '<html xmlns="http://www.w3.org/1999/xhtml"><head></head><body><div id="js_content"><p>正文</p></div></body></html>';
const key = `${wechat.biz}_2247480001_1`;
/** 照 readDocument 的样子给一页：默认是短链接打开的、什么都齐的那篇 */
const page = ({ url = wechat.shortLink, script = wechat.pageScript(), ...rest } = {}) => ({
  url,
  scripts: ["window.unrelated = 1;", script],
  title: "\n      虚构的公众号文章\n    ",
  account: "\n        虚构公众号\n      ",
  author: "张三",
  summary: "一句话摘要",
  cover: "https://mmbiz.qpic.cn/fake/cover-og.jpg",
  shortLink: wechat.shortLink,
  originalMark: true,
  page: whole,
  ...rest,
});
const read = (options) => plain(article().fromPage(page(options)));

test("公众号：读到的整理成交给 himind 的那一包，除了整页和后台检查用的假文章一样；微信的 http 地址换成 https", () => {
  const found = read();
  assert.equal(found.key, key, "防止按别的认同一篇，短链接、长链接打开存成两份");
  assert.deepEqual(found.raw, {
    type: "article", biz: wechat.biz, mid: "2247480001", idx: "1", sn: "0123456789abcdef",
    title: "虚构的公众号文章", summary: "一句话摘要",
    account: { name: "虚构公众号", avatar: "https://mmbiz.qpic.cn/fake/avatar.png", user_name: "gh_fake000001", alias: "fakeaccount" },
    author: "张三", published: wechat.published, url: wechat.shortLink, cover: "https://mmbiz.qpic.cn/fake/cover.jpg", original: true,
    page: whole,
  }, "防止插件交的和后台认的字段对不上（后台的假文章 app/Tests/AgentTests/Support/FakeWechat.swift），封面、头像留着 http 下载不了；"
    + "也防注释掉的旧编号、先声明成空的那句被当真");
  const plainPage = read({ script: wechat.pageScript({ original: false }), originalMark: false, author: "", summary: "" });
  assert.equal(plainPage.raw.original, false, "防止不是原创的标成原创");
  assert.equal(plainPage.raw.author, "", "防止没署名时编一个");
});

test("公众号：照页面脚本的原文读——直接写数字的发布时间、字符编码只还原一遍、不像样的编码不出错", () => {
  const script = wechat.pageScript().replace(/var ct = "\d+";/, `var ct = ${wechat.published};`)
    .replace(`var alias = "fakeaccount" || "";`, `var alias = "a&#38;lt;b&#99999999;";`);
  const found = read({ script });
  assert.equal(found.raw.published, wechat.published, "防止直接写数字的发布时间读不到");
  assert.equal(found.raw.account.alias, "a&lt;b&#99999999;", "防止 &#38;lt; 被还原两遍变成 <、不像样的编码让整页读不了");
});

test("公众号：长链接打开、页面脚本里没写编号的从地址里拿；原文链接只留认文章的几项，登录凭据不交出去", () => {
  const long = `https://mp.weixin.qq.com/s?__biz=${encodeURIComponent(wechat.biz)}&mid=2247480002&idx=2&sn=abc&key=SECRET&pass_ticket=SECRET&uin=SECRET#rd`;
  const found = read({ url: long, script: wechat.pageScript({ mid: "", idx: "", withBiz: false }) });
  assert.equal(found.key, `${wechat.biz}_2247480002_2`, "防止长链接打开的读不到编号");
  const noShort = read({ shortLink: "" });
  assert.equal(noShort.raw.url, `https://mp.weixin.qq.com/s?__biz=${encodeURIComponent(wechat.biz)}&mid=2247480001&idx=1&sn=0123456789abcdef`,
    "防止原文链接是空的、留着 http，或者带着 #rd 这些尾巴");
  const bare = read({ shortLink: "", script: wechat.pageScript().replace(/var msg_link[^\n]*/, "") });
  assert.equal(bare.raw.url, `https://mp.weixin.qq.com/s?__biz=${encodeURIComponent(wechat.biz)}&mid=2247480001&idx=1&sn=0123456789abcdef`,
    "防止自己拼的原文链接缺校验码，微信打不开");
  const ready = plain(article().prepare(page({ url: long, script: wechat.pageScript({ mid: "", idx: "", withBiz: false }) }), "save"));
  assert.ok(!JSON.stringify(ready.payload).includes("SECRET"), "防止微信电脑版带过来的登录凭据交给 himind、存进资料库");
  assert.equal(ready.payload.page_url, `https://mp.weixin.qq.com/s?__biz=${encodeURIComponent(wechat.biz)}&mid=2247480002&idx=2&sn=abc`);
  assert.equal(article().articleUrl(`${wechat.shortLink}?scene=1&key=SECRET&pass_ticket=SECRET#rd`), wechat.shortLink,
    "防止问存过没有时带的这一页的地址夹着登录凭据（交给 himind 划名单用，和存的时候一样剥干净）");
});

test("公众号：按钮一出来认的编号（只看地址和页面脚本）和保存时交出去的一样；认不出的回空的", () => {
  const { articleKey } = article();
  const long = `https://mp.weixin.qq.com/s?__biz=${encodeURIComponent(wechat.biz)}&mid=2247480002&idx=2&sn=abc`;
  for (const options of [{}, { url: long, script: wechat.pageScript({ mid: "", idx: "", withBiz: false }) }]) {
    const one = page(options);
    assert.equal(articleKey({ url: one.url, scripts: one.scripts }), read(options).key,
      "防止按钮问 himind 用的编号和存的时候不一样：存过的打开不是蓝勾，点完蓝勾也对不上这个按钮");
  }
  assert.equal(articleKey({ url: "https://mp.weixin.qq.com/s/x", scripts: [wechat.pageScript({ withBiz: false })] }), "", "防止把注释掉的旧编号当真");
  assert.equal(articleKey({ url: "不是地址", scripts: [] }), "", "防止地址读不懂时出错，按钮放不上");
});

test("公众号：缺编号、标题、公众号名、正文、发布时间的不发，说清楚缺什么；小绿书说暂时存不了", () => {
  const { TEXT } = article();
  const problem = (options) => read(options).problem;
  assert.equal(problem({ url: "https://mp.weixin.qq.com/s/x", script: wechat.pageScript({ withBiz: false }) }), TEXT.noId, "防止没有公众号编号也发，或者把注释掉的旧编号当真");
  assert.equal(problem({ script: wechat.pageScript({ mid: "abc" }) }), TEXT.noId, "防止编号不是数字的也发");
  assert.equal(problem({ script: wechat.pageScript().replace(`var biz = "" || "${wechat.biz}";`, `var biz = "不是编号";`) }), TEXT.noId, "防止编号格式和后台认的不一样，发过去才被退回");
  assert.equal(problem({ title: "  " }), TEXT.noTitle, "防止没标题的存成一篇空名字的");
  assert.equal(problem({ account: "\n " }), TEXT.noAccount, "防止没公众号名的发过去被后台退回，提示说不清");
  assert.equal(problem({ page: "" }), TEXT.noBody, "防止没正文的也存");
  assert.equal(problem({ script: wechat.pageScript({ ct: null }) }), TEXT.noTime, "防止没有发布时间时拿别的时间顶上");
});

test("公众号短文（第 08 张）：字从页面上那一块取、没有再看页面脚本，分段留着；标题是第一行；没字的说清", () => {
  const { TEXT } = article();
  const skeleton = '<html xmlns="http://www.w3.org/1999/xhtml"><head><link rel="stylesheet" href="https://res.wx.qq.com/x.css"/></head><body></body></html>';
  // 照 readDocument 读短文页的样子：没有标题区，整页只有样式；字是 #js_text_desc 里的，分行照页面（前后带着空白、空行）
  // 网页标题（og:title）是整段字
  const post = (options) => read({ title: wechat.textPost, script: wechat.pageScript({ type: "10" }), page: skeleton,
    text: `\n  ${wechat.textPost.replace(/\n/g, "\n  ")}\n\n`, ...options });
  const shown = post();
  assert.equal(shown.raw.type, "text", "防止短文当普通图文存，或者还说存不了");
  assert.equal(shown.raw.text, wechat.textPost, "防止字丢了分段、带着每行前后的空白和前后的空行");
  assert.equal(shown.raw.title, "今天只说一件事：", "防止短文拿整段字当标题，列表里一行塞不下；或者没有标题区就说缺标题存不了");
  assert.equal(post({ text: `${"字".repeat(50)}\n第二行` }).raw.title, `${"字".repeat(40)}…`, "防止第一行很长时标题撑满一行");
  assert.equal(shown.raw.page, skeleton, "防止只有样式的整页没交过去，原版没有微信的样式");
  const inScript = `${wechat.pageScript({ type: "10" })}\n    var TextContentNoEncode = window.a_value_which_never_exists || `
    + `'${wechat.textPost.replace(/\n/g, "\\x0a").replace(/&/g, "\\x26").replace(/</g, "\\x3c")}';`;
  const fromScript = post({ text: "", script: inScript });
  assert.equal(fromScript.raw.text, wechat.textPost, "防止页面上那一块空着（还没填）时存不了，或者脚本里的转义没换回字");
  assert.equal(post({ text: "  \n " }).problem, TEXT.noText, "防止没字的短文存成空的一条");
  assert.equal(post({ page: "" }).raw?.text, wechat.textPost, "防止整页没取到（没有 #js_text_desc 那一块）时短文也存不了");
  assert.equal(plain(article().prepare(page({ title: "", script: wechat.pageScript({ type: "10" }), text: wechat.textPost }), "save")).savedText,
    "已保存「虚构公众号」的短文", "防止短文存好了说成文章");
  const windowVars = wechat.pageScript({ type: "10" }).replace(/var item_show_type = "10";/, "window.item_show_type = '10' || '';");
  assert.equal(post({ script: windowVars }).raw?.type, "text", "防止页面脚本写成 window.item_show_type = 的认不出类型（开源项目 RSSHub 见过这种写法）");
  const fake = wechat.pageScript({ type: "10" }).replace(/var item_show_type = "10";/, "window.fake_item_show_type = '10';");
  assert.equal(post({ script: fake }).raw?.type, "article", "防止名字只是带着 item_show_type 的别的变量被当真（没写类型照老页面算普通图文）");
});

test("公众号小绿书（第 08 张）：图从页面脚本里取（每张自己那一层的地址、宽高，套着的不算），字从页面上那一块取、没有再看页面脚本；标题照网页标题", () => {
  const { TEXT } = article();
  // 照 readDocument 读小绿书页的样子：没有正文区，整页是空的；网页标题是小绿书的标题；字是 #js_image_desc 里的
  const script = `${wechat.pageScript({ type: "8", mid: wechat.pictureMid })}\n${wechat.pictureScript()}\n${wechat.pictureSsr}`;
  const post = (options) => read({ title: "周末", script, page: "", text: wechat.pictureText, ...options });
  const shown = post();
  assert.equal(shown.raw.type, "picture", "防止小绿书还说存不了");
  assert.deepEqual(shown.raw.pictures, wechat.pictures,
    "防止水印这种套着的图也当成一张、地址里夹着 ] { 就断错、http 的图下载不了、没写宽高的读成 NaN（和后台的假小绿书一样）");
  assert.equal(shown.raw.text, wechat.pictureText, "防止小绿书的字丢了");
  assert.equal(shown.raw.title, "周末", "防止有标题时不用它");
  assert.equal(shown.raw.page, "", "防止小绿书交一份用不上的整页");
  assert.equal(post({ text: "" }).raw.text, wechat.pictureText, "防止页面上那一块空着时字丢了，或者页面脚本里的 \\n、&amp; 没换回来");
  const cgi = `${wechat.pageScript({ type: "8", mid: wechat.pictureMid })}\n${wechat.pictureScript({ form: "cgi" })}`;
  assert.deepEqual(post({ script: cgi }).raw.pictures, wechat.pictures, "防止写成 cgiDataNew 里 picture_page_info_list: [...] 的认不出");
  const titled = (options) => post({ title: "", ...options }).raw.title;
  assert.equal(titled({ script: script.replace("var msg_title = '虚构的公众号文章'", "var msg_title = ''") }), "周末去看海。",
    "防止没写标题的小绿书存不了，拿第一行字顶上");
  assert.equal(titled({ script: script.replace("var msg_title = '虚构的公众号文章'", "var msg_title = ''").replace(wechat.pictureSsr, ""), text: "" }),
    "小绿书", "防止没标题也没字的小绿书存不了");
  assert.equal(post({ script: wechat.pageScript({ type: "8" }) }).problem, TEXT.noPictures, "防止没取到图的小绿书存成空的一条");
  assert.equal(plain(article().prepare(page({ title: "", script, text: wechat.pictureText }), "save")).savedText, "已保存「虚构公众号」的小绿书",
    "防止小绿书存好了说成文章、短文");
});

test("公众号：被删、违规、暂时看不了的页不发，照微信的原话说清；验证页不发、不绕，请用户先验证", () => {
  const { TEXT } = article();
  // 照 readDocument 读这种页的样子：没有标题、公众号名、正文区，只有微信写的那一句
  const notice = (options) => read({ title: "", account: "", page: "", script: "", ...options }).problem;
  assert.equal(notice({ notice: "  该内容已被发布者删除\n " }), `${TEXT.notArticle}，微信提示「该内容已被发布者删除」`,
    "防止被删的文章说「没找到文章编号，请刷新页面后重试」，让人白刷新");
  assert.equal(notice({ notice: "此内容因违规无法查看" }), `${TEXT.notArticle}，微信提示「此内容因违规无法查看」`, "防止违规的说不清原因");
  assert.equal(notice({ notice: "字".repeat(80) }), `${TEXT.notArticle}，微信提示「${"字".repeat(40)}…」`, "防止微信写了一大段时提示撑满屏幕");
  const verify = "https://mp.weixin.qq.com/mp/wappoc_appmsgcaptcha?poc_token=fake&target_url=x";
  assert.equal(notice({ url: verify, notice: "环境异常" }), TEXT.verify, "防止验证页当成「不是文章」，用户不知道验证以后就能存");
  assert.equal(notice({ script: "var PAGE_MID='mmbizwap:secitptpage/verify.html';" }), TEXT.verify,
    "防止认不出微信自己的浏览器里打开的验证页（那种没有「环境异常」几个字）");
  assert.equal(notice({ verifyButton: true }), TEXT.verify, "防止只认地址，换了地址的验证页认不出");
  assert.equal(read({ notice: "该内容已被发布者删除", verifyButton: true }).problem, undefined, "防止有正文的文章页里夹着一样样子的提示块、按钮就存不了");
  assert.equal(read({ script: `${wechat.pageScript()}\n    var poc_token = "x";` }).problem, undefined,
    "防止正常文章的脚本里碰巧有验证用的字样就存不了");
});

test("公众号：付费文章没买的只存看得到的试读部分，交过去标明、提示里也说；买过的、普通文章不标", () => {
  const trial = plain(article().prepare(page({ script: wechat.pageScript({ paid: "" }) }), "save"));
  assert.equal(trial.payload.raw.trial, true, "防止付费文章只存了试读部分却当成全文");
  assert.equal(trial.savedText, "已保存「虚构公众号」的文章（付费文章，仅保存了试读部分）", "防止存好了不说只存了试读部分");
  assert.equal(read({ script: wechat.pageScript({ paid: "0" }) }).raw.trial, true, "防止没买写成 0 的认不出");
  assert.equal(read({ script: wechat.pageScript({ paid: "1" }) }).raw.trial, undefined, "防止买过的付费文章标成试读");
  assert.equal(read().raw.trial, undefined, "防止普通文章也带上试读标记，和后台的假文章对不上");
});

test("公众号：别的类型（视频、音频这些）有正文区的照普通图文存，没正文区的不猜；没写类型的老页面照常存", () => {
  const { TEXT } = article();
  assert.equal(read({ script: wechat.pageScript({ type: "5" }) }).raw?.type, "article", "防止有正文的视频文章存不了");
  assert.equal(read({ script: wechat.pageScript({ type: "5" }), page: "" }).problem, TEXT.unknownType, "防止没正文的别的类型硬存，或者说「请更新插件」误导人");
  assert.equal(read({ script: wechat.pageScript().replace(/var item_show_type[^\n]*/, "") }).problem, undefined, "防止没写类型的老页面存不了");
});

test("公众号：拼成第 2 版的收件请求，编号、原文链接、打开的地址都对；成功的提示带公众号名", () => {
  const ready = plain(article().prepare(page({ url: `${wechat.shortLink}?scene=1` }), "save", "2026-12-03T01:00:00Z"));
  assert.deepEqual(ready.memberIds, [key], "防止存好后按钮认不出自己存好了");
  const { raw, ...request } = ready.payload;
  assert.deepEqual(request, {
    version: 2, source: "wechat", action: "save", page_url: wechat.shortLink,
    root: { kind: "article", id: key, url: wechat.shortLink }, captured_at: "2026-12-03T01:00:00Z",
  }, "防止收件请求的来源、种类、编号和后台认的对不上");
  assert.equal(raw.title, "虚构的公众号文章", "防止原始数据没放进 raw");
  assert.equal(ready.savedText, "已保存「虚构公众号」的文章", "防止存好了不说存的是哪个公众号的");
  assert.deepEqual(plain(article().prepare(page({ title: "" }), "save")), { problem: "没找到文章标题，请刷新页面后重试" }, "防止缺东西时还拼出请求");
});

test("2026-12 的真短文、小绿书（第 08 张，拿用户给的两篇核对）：公众号名、头像、编号只写在 cgiDataNew 那一层；摘要里的 \\x0a 换回来；照类型认得出", () => {
  const { TEXT, isShare } = article();
  const shared = read({ account: "", script: wechat.pageScript({ account: "cgi" }), summary: "第一行\\x0a\\x0a第二行" });
  assert.deepEqual(plain(shared.raw.account), {
    name: "虚构公众号", avatar: "https://mmbiz.qpic.cn/fake/avatar.png", user_name: "gh_fake000001", alias: "fakeaccount",
  }, "防止页面上没有公众号名那一栏、头像和编号不写 var 时存不了、存成没头像的，或者拿了套在里面的「别的公众号」");
  assert.equal(shared.raw.summary, "第一行 第二行", "防止摘要里夹着字面的 \\x0a");
  assert.equal(read({ account: "", script: wechat.pageScript() }).problem, TEXT.noAccount, "防止页面上、cgiDataNew 里都没有公众号名时拿空的顶上");
  assert.deepEqual(["0", "8", "10"].map((type) => isShare([wechat.pageScript({ type })])), [false, true, true],
    "防止页面上那一块还没画出来时认不出是短文、小绿书，按钮不等时间那一行就放弃");
  assert.equal(isShare([]), false, "防止没写类型的老页面当成短文、小绿书去等一行永远不来的字");
});
