import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";
import * as fake from "./仿推特数据.mjs";
import { load, plain, read } from "./vm装载.mjs";
import { collects, flowHarness, ok, prepareOk } from "./保存流程替身.mjs";

// 每条断言后面的话说明它防的是什么问题。插件脚本按 manifest 的分组装进隔离的 vm 里跑（vm装载.mjs）；公众号的在 公众号单元测试.mjs。

const ids = (list) => plain(list).map((item) => item.rest_id);
const extractor = () => load(["平台/推特/换成旧结构.js", "平台/推特/抽取响应.js"]).HimindXExtract;
const tweetData = () => load(["通用/协议.js", "平台/推特/推文数据.js"]).HimindXTweets;

test("抽取：首页里普通推文、受限推文、转推原文都收，广告和推荐关注不收", () => {
  const original = fake.tweet(301, { handle: "origin", photos: 4 });
  const retweet = fake.tweet(300, { retweetOf: original });
  const quoted = fake.tweet(700, { article: "preview" });
  const quoting = fake.tweet(101, { quote: quoted });
  const response = fake.homeTimeline([
    fake.entry(fake.tweet(100)),
    fake.entry(quoting),
    fake.entry(fake.limited(fake.tweet(102))),
    fake.entry(retweet),
    fake.entry(fake.tweet(900), { promoted: true }),
    fake.recommendedUser("someone"),
  ]);
  const { tweets, promotedIds } = extractor().extract(response);
  assert.deepEqual(ids(tweets), ["100", "101", "102", "300", "301"], "防止漏收受限推文或转推原文，或把推荐关注的人当成推文");
  assert.deepEqual(plain(promotedIds), ["900"], "防止广告出现保存按钮");
  assert.equal(plain(tweets)[1].quoted_status_result.result.rest_id, "700", "防止引用的推文从外层原始数据里被拆掉");
});

test("抽取：推特任何页面的 GraphQL 都收，不按页面列白名单", () => {
  const extract = extractor();
  for (const op of ["HomeTimeline", "TweetDetail", "TweetResultByRestId", "UserTweets", "SearchTimeline", "Bookmarks", "Likes", "ListLatestTweetsTimeline"]) {
    assert.equal(extract.isGraphqlUrl(`https://x.com/i/api/graphql/abc123/${op}?variables=%7B%7D`), true, `防止 ${op} 页面没有按钮（v0.3.0 个人主页、书签都没有）`);
  }
  assert.equal(extract.isGraphqlUrl("https://x.com/i/api/2/badge_count/badge_count.json"), false, "防止去解析和推文无关的请求");
  const { tweets } = extract.extract(fake.userTweets([fake.entry(fake.tweet(500, { handle: "author" }))]));
  assert.deepEqual(ids(tweets), ["500"], "防止个人主页的数据结构抽不出推文");
});

test("缓存：首页只有长文开头，长文页带全文，先后顺序怎样都留住全文，新计数照样更新", () => {
  const cache = tweetData();
  cache.add([fake.tweet(700, { article: "preview", likes: 1 })]);
  assert.match(cache.prepare("700", "save", "https://x.com/home").problem, /长文/, "防止只存下长文的开头");
  cache.add([fake.tweet(700, { article: "full", likes: 2 })]);
  cache.add([fake.tweet(700, { article: "preview", likes: 3 })]);
  const { payload, savedText } = cache.prepare("700", "save", "https://x.com/home");
  const root = plain(payload.raw.tweets)[0];
  assert.equal(root.article.article_results.result.content_state.blocks.length, 3, "防止回到首页后长文全文被首页那份冲掉");
  assert.equal(root.legacy.favorite_count, 3, "防止后到的新数据（点赞数等）被旧数据挡住");
  assert.equal(savedText, "已保存 @tester 的长文", "防止成功提示不说是长文");
});

test("打包：点对话里哪一条都存整个对话，记在第一条名下，推文串和评论分得清", () => {
  const cache = tweetData();
  cache.add([
    fake.tweet(103, { conversation: 100, replyTo: 100, handle: "other" }),
    fake.tweet(100),
    fake.tweet(105, { conversation: 100, replyTo: 100 }),
    fake.tweet(106, { conversation: 100, replyTo: 105 }),
    fake.tweet(107, { conversation: 100, replyTo: 103 }),
    fake.tweet(200),
  ]);
  const prepared = cache.prepare("103", "save", "https://x.com/i/status/103");
  assert.equal(prepared.key, "100", "防止点评论时另记一条收藏（用户定的：点评论等于存整串）");
  assert.equal(prepared.payload.root.id, "100", "防止 himind 把同一个对话按不同编号存好几份");
  assert.deepEqual(ids(prepared.payload.raw.tweets), ["100", "103", "105", "106", "107"], "防止漏掉推文串或评论，或顺序乱掉，或混进别的对话");
  assert.deepEqual(plain(prepared.memberIds), ["100", "103", "105", "106", "107"], "防止存好后对话里有的推文不变蓝");
  assert.equal(prepared.savedText, "已保存 @tester 的推文串（3 条），含 2 条评论", "防止提示说不清存了多少；作者在评论区回别人的算评论");
  assert.equal(prepared.updatedText, "已重新抓取，现含 2 条评论", "防止重新抓取后不知道补到了多少评论");
  assert.equal(cache.keyOf("106"), "100", "防止串里后面几条按自己的编号算");
  assert.equal(cache.keyOf("999"), "999", "防止还没收到数据的推文没有归属");
  assert.equal(prepared.payload.source, "x", "防止来源平台没写进收件请求");
  assert.equal(prepared.payload.root.kind, "tweet", "防止推文被当成别的种类收");
  assert.equal(prepared.payload.raw.conversation_id, "100", "防止对话编号没跟着推文放进 raw，后台认不出是哪个对话");
  assert.match(cache.prepare("999", "save", "").problem, /刷新/, "防止没抓到的推文点了没反应");
  cache.add([fake.tweet(801, { conversation: 800, replyTo: 800, handle: "replier" })]);
  assert.match(cache.prepare("801", "save", "").problem, /第一条尚未加载/, "防止只存下推文串的半截");
});

test("打包：账号名兼容推特新旧两种用户结构", () => {
  const cache = tweetData();
  cache.add([fake.tweet(1, { handle: "new_shape" }), fake.tweet(2, { handle: "old_shape", oldShape: true })]);
  assert.equal(cache.prepare("1", "save", "").savedText, "已保存 @new_shape 的推文", "防止新结构的账号名丢失");
  assert.equal(cache.prepare("2", "save", "").savedText, "已保存 @old_shape 的推文", "防止旧结构的账号名丢失");
});

test("缓存：广告只认没正常出现过的；最多留 5000 条，最早的先丢", () => {
  const cache = tweetData();
  cache.addPromoted(["900", "901"]);
  cache.add([fake.tweet(901)]);
  assert.equal(cache.isPromoted("900"), true, "防止广告出现保存按钮");
  assert.equal(cache.isPromoted("901"), false, "防止同一条推文正常出现时也被当成广告");
  cache.add(Array.from({ length: 5001 }, (_, index) => fake.tweet(10000 + index)));
  assert.equal(cache.conversation("901"), null, "防止缓存无限长大拖慢页面");
  assert.equal(cache.conversation("10000"), null, "防止淘汰的不是最早的");
  assert.notEqual(cache.conversation("15000"), null, "防止最新的被丢掉");
});

test("收件约定：批查去重；大小上限和假后台一致", () => {
  const { HimindProtocol: protocol } = load(["通用/协议.js"]);
  assert.deepEqual(plain(protocol.makeCollectedQuery({ source: "x", ids: ["1", "1", "2", ""] })), { version: 2, source: "x", ids: ["1", "2"] }, "防止批查重复发同一编号");
  assert.deepEqual(plain(protocol.makeCollectedQuery({ source: "wechat", ids: ["a"], pageUrl: "https://mp.weixin.qq.com/s/Short1" })),
    { version: 2, source: "wechat", ids: ["a"], page_url: "https://mp.weixin.qq.com/s/Short1" }, "防止公众号问存过没有时没带这一页的地址（手机发来的名单划不掉）");
  assert.throws(() => protocol.makeCollect({ source: "x", kind: "tweet", action: "save", rootId: "1", raw: {} }), "防止发出没有内容的收件请求");
  assert.throws(() => protocol.makeCollect({ source: "x", kind: "photo", action: "save", rootId: "1", raw: { tweets: [{}] } }), "防止发出后台认不出种类的收件请求");
  const article = plain(protocol.makeCollect({ source: "wechat", kind: "article", action: "save", rootId: "a", raw: { title: "标题" }, capturedAt: "t" }));
  assert.deepEqual(article, { version: 2, source: "wechat", action: "save", page_url: "", root: { kind: "article", id: "a", url: "" }, raw: { title: "标题" }, captured_at: "t" }, "防止文章的原始数据没放进 raw，或者混进推文的字段");
  const backend = readFileSync(new URL("./假后台.py", import.meta.url), "utf8");
  const [, a, b, c] = backend.match(/MAX_BODY_BYTES = (\d+) \* (\d+) \* (\d+)/);
  assert.equal(Number(a) * Number(b) * Number(c), protocol.MAX_BODY_BYTES, "防止长文连评论超过假后台上限被拒（v0.3.0 只收 1MB）");
  const [, d, e, f] = backend.match(/MAX_PAGE_BYTES = (\d+) \* (\d+) \* (\d+)/);
  assert.equal(Number(d) * Number(e) * Number(f), protocol.MAX_PAGE_BYTES);
  assert.equal(Number(backend.match(/^VERSION = (\d+)/m)[1]), protocol.VERSION, "防止假后台还照旧版本的样子收，插件发错了格式检查也发现不了");
});

function hookHarness(fetchBody) {
  const posted = [];
  class FakeXhr {
    constructor() {
      this.listeners = [];
      this.responseType = "";
    }
    addEventListener(type, listener) {
      if (type === "load") this.listeners.push(listener);
    }
    finish(body) {
      if (this.responseType === "json") this.response = body;
      else this.responseText = body;
      this.listeners.forEach((listener) => listener());
    }
  }
  const opened = [];
  FakeXhr.prototype.open = function open(method, url) {
    opened.push(url);
  };
  const window = {
    location: { origin: "https://x.com", href: "https://x.com/home" },
    postMessage: (message) => posted.push(plain(message)),
    fetch: async () => new Response(JSON.stringify(fetchBody)),
  };
  const context = load(["平台/推特/换成旧结构.js", "平台/推特/抽取响应.js", "平台/推特/抓取页面数据.js"], { XMLHttpRequest: FakeXhr, window });
  return { context, posted, opened, window, FakeXhr };
}

test("抓取：推特自己的请求照常，读到的推文交给界面那边；坏数据不影响推特", async () => {
  const body = fake.homeTimeline([fake.entry(fake.tweet(100))]);
  const { posted, opened, window, FakeXhr } = hookHarness(fake.tweetResultByRestId(fake.tweet(700, { article: "full" })));
  const text = new FakeXhr();
  text.open("GET", "https://x.com/i/api/graphql/a/HomeTimeline");
  text.finish(JSON.stringify(body));
  const json = new FakeXhr();
  json.responseType = "json";
  json.open("GET", "https://x.com/i/api/graphql/a/TweetDetail");
  json.finish(fake.tweetDetail([fake.entry(fake.tweet(200))]));
  const broken = new FakeXhr();
  broken.open("GET", "https://x.com/i/api/graphql/a/HomeTimeline");
  assert.doesNotThrow(() => broken.finish("{不是 JSON"), "防止推特返回怪数据时插件把页面弄出错");
  const other = new FakeXhr();
  other.open("GET", "https://x.com/i/api/2/badge_count.json");
  assert.equal(other.listeners.length, 0, "防止去监听和推文无关的请求");
  assert.equal(opened.length, 4, "防止推特自己的请求被拦住发不出去");
  const pageReads = await (await window.fetch("https://x.com/i/api/graphql/a/TweetResultByRestId")).json();
  await new Promise((resolve) => setTimeout(resolve, 20));
  assert.equal(pageReads.data.tweetResult.result.rest_id, "700", "防止推特自己读 fetch 响应时读不到（插件只能读复制品）");
  assert.deepEqual(posted.map((message) => message.tweets.map((item) => item.rest_id)), [["100"], ["200"], ["700"]], "防止普通文本、JSON 类型、fetch 三种响应有哪种漏收");
  assert.ok(posted.every((message) => message.channel === "himind-save" && message.kind === "x-tweets"), "防止界面那边认不出消息");
});

test("新版推特：推文补回旧结构那几样，后台和打包照旧读；推特自己的对象不改，旧结构的原样放过", () => {
  const quoted = fake.newTweet(101, { handle: "quoted" });
  const original = fake.newTweet(301, { handle: "origin", photos: 1 });
  const main = fake.newTweet(100, { handle: "tester_a", photos: 2, quote: quoted, likes: 7 });
  const reply = fake.newTweet(105, { conversation: 100, replyTo: 100, handle: "tester_a" });
  const response = fake.homeTimeline([fake.entry(main), fake.entry(fake.newTweet(300, { retweetOf: original })), fake.entry(reply)]);
  const before = JSON.stringify(response);
  const { tweets } = extractor().extract(response);
  const byId = Object.fromEntries(plain(tweets).map((item) => [item.rest_id, item]));
  assert.deepEqual(Object.keys(byId).sort(), ["100", "105", "300", "301"], "防止新版的推文、转推原文没收到（新版推特上一个按钮都没有）");
  const legacy = byId["100"].legacy;
  assert.equal(legacy.full_text, main.details.full_text, "防止存下的推文没有正文");
  assert.equal(legacy.created_at, "Thu Oct 22 08:00:00 +0000 2026", "防止发布时间丢了（后台照旧写法读时间）");
  assert.equal(legacy.favorite_count, 7, "防止点赞数这类计数丢了");
  assert.equal(legacy.user_id_str, "u-tester_a", "防止认不出作者，推文串分不清");
  assert.equal(legacy.conversation_id_str, "100", "防止新版自己留在 legacy 里的对话编号被盖掉");
  assert.deepEqual(legacy.extended_entities.media.map((item) => [item.type, item.url]), [["photo", "https://t.co/p100"], ["photo", "https://t.co/p100"]],
    "防止图片丢了，或正文末尾图片的短链没认出来、留在正文里");
  assert.equal(legacy.quoted_status_permalink.url, "https://t.co/q100", "防止引用推文的短链留在正文里");
  assert.equal(byId["100"].quoted_status_result.result.legacy.full_text, "虚构推文 101", "防止引用的那条没有正文");
  assert.equal(byId["100"].quoted_tweet_results, undefined, "防止引用的那条在原始数据里存两份");
  assert.equal(byId["105"].legacy.in_reply_to_status_id_str, "100", "防止回复关系丢了，推文串和评论分不清");
  assert.equal(byId["300"].legacy.retweeted_status_result.result.legacy.full_text, original.details.full_text, "防止转推的原文没有正文");
  assert.equal(JSON.stringify(response), before, "防止改了推特自己的对象，推特页面跟着出怪事");
  const classic = load(["平台/推特/换成旧结构.js"]).HimindXClassic;
  const old = fake.tweet(1);
  assert.equal(classic.upgrade(old), old, "防止旧结构的推文被改动");
  const article = classic.upgrade(fake.newTweet(700, { article: "preview" }));
  assert.equal(article.article.article_results.result.cover_media.media_info.original_img_url, "https://img.invalid/cover.jpg", "防止长文封面丢了");
});

test("新版推特：补好的推文照旧能打包，推文串和评论分得清", () => {
  const cache = tweetData();
  const { tweets } = extractor().extract(fake.tweetDetail([
    fake.entry(fake.newTweet(100, { handle: "tester_a" })),
    fake.thread([fake.newTweet(105, { conversation: 100, replyTo: 100, handle: "tester_a" })]),
    fake.thread([fake.newTweet(103, { conversation: 100, replyTo: 100, handle: "other" })]),
  ]));
  cache.add(plain(tweets));
  const { savedText, payload } = cache.prepare("103", "save", "https://x.com/tester_a/status/100");
  assert.equal(savedText, "已保存 @tester_a 的推文串（2 条），含 1 条评论", "防止新版推特上存的推文串和评论数不对");
  assert.deepEqual(plain(payload.raw.tweets).map((item) => item.rest_id), ["100", "103", "105"], "防止对话里有哪条没交出去");
});

test("新版推特：长文页单独送来的全文（编号在外面一层、名字换成下划线）也收，换回旧写法，和只带开头的那份合成一条能存", () => {
  const extract = extractor();
  const cache = tweetData();
  const preview = () => plain(extract.extract(fake.restIdResult(700, fake.newTweet(700, { handle: "writer", article: "preview" }))).tweets);
  cache.add(preview());
  assert.match(cache.prepare("700", "save", "https://x.com/writer/status/700").problem, /长文/, "防止只存下长文的开头");
  const body = fake.restIdResult(700, fake.articleBody(700, { handle: "writer" }));
  const { tweets } = extract.extract(body);
  assert.deepEqual(ids(tweets), ["700"], "防止编号只在外面一层的那份漏收（长文页点保存说只加载了开头）");
  const content = plain(tweets)[0].article.article_results.result.content_state;
  assert.equal(content.entityMap[0].value.data.mediaItems[0].mediaId, "m1", "防止长文里的图片后台认不出");
  assert.deepEqual(content.blocks[1].entityRanges, [{ key: 1, offset: 11, length: 2 }], "防止段落里的链接丢了");
  assert.equal("entity_map" in content, false, "防止新旧两种写法都带着，全文多占一倍");
  const sent = body.data.tweet_result_by_rest_id.result.article.article_results.result.content_state;
  assert.equal("entity_map" in sent && !("entityMap" in sent), true, "防止改了推特自己的对象");
  cache.add(plain(tweets));
  cache.add(preview());
  const { savedText, payload } = cache.prepare("700", "save", "https://x.com/writer/status/700");
  assert.equal(savedText, "已保存 @writer 的长文", "防止新版长文页上点保存还是被拦");
  const root = plain(payload.raw.tweets)[0];
  assert.equal(root.article.article_results.result.content_state.blocks.length, 4, "防止评论那份只带开头，把全文冲掉");
  assert.equal(root.legacy.created_at, "Thu Oct 22 08:00:00 +0000 2026", "防止全文那份没有发布时间，把推文本身的冲掉");
});

test("新版推特：直接打开推文链接时跟着网页送来的数据也收；别的 JSON 不碰，推特拿到的照旧", () => {
  const { context, posted } = hookHarness({});
  const page = { JSON: vm.runInContext("JSON", context) }; // 网页自己的 JSON（vm 里那一份），插件接管的就是它
  const detail = JSON.stringify(fake.tweetDetail([fake.entry(fake.newTweet(150, { handle: "direct" }))]));
  const parsed = page.JSON.parse(detail);
  assert.deepEqual(plain(parsed), JSON.parse(detail), "防止推特自己拆出来的数据被改");
  assert.deepEqual(posted.map((message) => message.tweets.map((item) => item.rest_id)), [["150"]], "防止直接打开推文链接时没有内容，点保存只说刷新（刷新也没用）");
  page.JSON.parse('{"data":{"viewer":{"rest_id":"1"}}}');
  page.JSON.parse(JSON.stringify({ settings: { rest_id: "x".repeat(300) } }));
  assert.equal(posted.length, 1, "防止把和推文无关的 JSON 也拿去找推文");
  assert.throws(() => page.JSON.parse("{坏的"), "防止接管 JSON.parse 后坏 JSON 不再报错，推特自己的出错处理失灵");
});

test("新版推特：api.x.com/graphql/… 的请求也收", () => {
  const extract = extractor();
  assert.equal(extract.isGraphqlUrl("https://api.x.com/graphql/jbbpMZyox_LlWQ3XWrW1bA/HomeTimeline?variables=%7B%7D"), true, "防止新版首页的数据没收");
  assert.equal(extract.isGraphqlUrl("https://api.x.com/1.1/hashflags.json"), false, "防止去解析和推文无关的请求");
});

test("保存流程：成功变蓝勾；蓝勾再点是重新抓取，失败也保持蓝勾", async () => {
  let next = ok("accepted");
  const { flowApi, toasts, sent, channels } = flowHarness({ reply: (message) => (message.type === "himind:collect" ? next : ok("ok")) });
  const button = flowApi.create({ source: "x", keyOf: String, prepare: prepareOk }).makeButton("100");
  assert.equal(button.dataset.state, "default", "防止没点过就显示别的状态");
  await button.activate();
  assert.equal(button.dataset.state, "saved", "防止保存成功不变蓝勾");
  assert.deepEqual(toasts.at(-1), ["已保存 100", "success"], "防止成功没有提示");
  assert.deepEqual(plain(channels[0].posted), [{ type: "saved", ids: ["100", "100"] }], "防止别的标签页不知道这条已经存了");
  next = { kind: "connection" };
  await button.activate();
  assert.equal(collects(sent).at(-1).payload.action, "refresh", "防止蓝勾再点被当成普通保存");
  assert.equal(button.dataset.state, "saved", "防止重新抓取失败把已存好的标成失败");
  assert.match(toasts.at(-1)[0], /无法连接 himind/, "防止重新抓取失败不告诉用户");
});

test("保存流程：连不上变红可重试；已存过、从废纸篓放回都变蓝；内容不全只提示不发送；插件更新过提示刷新", async () => {
  let next = { kind: "connection" };
  const { flowApi, toasts, sent } = flowHarness({ reply: (message) => (message.type === "himind:collect" ? next : ok("ok")) });
  const flow = flowApi.create({
    source: "x",
    keyOf: String,
    prepare: (id, action) => (id === "700" ? { problem: "这是一篇长文" } : prepareOk(id, action)),
  });
  const button = flow.makeButton("100");
  await button.activate();
  assert.equal(button.dataset.state, "failed", "防止 himind 没开时看起来像存好了");
  assert.deepEqual(toasts.at(-1), ["无法连接 himind", "failure"], "防止 himind 没开时看起来像存好了");
  next = ok("already_collected");
  await button.activate();
  assert.equal(button.dataset.state, "saved", "防止已存过的显示成没存");
  assert.deepEqual(toasts.at(-1), ["此前已保存", "already"], "防止已存过没有提示");
  next = ok("restored");
  await button.activate();
  assert.equal(button.dataset.state, "saved", "防止从废纸篓放回的显示成没存");
  assert.deepEqual(toasts.at(-1), ["已从废纸篓放回", "success"], "防止在废纸篓里的再存一次不知道它回来了（第 15 张工单）");
  const article = flow.makeButton("700");
  const before = collects(sent).length;
  await article.activate();
  assert.equal(collects(sent).length, before, "防止把只有开头的长文发出去");
  assert.deepEqual(toasts.at(-1), ["这是一篇长文", "notLoaded"], "防止内容不全时点了没反应");
  assert.equal(article.dataset.state, "default", "防止没发送也标成失败");

  const stale = flowHarness({ reply: () => ok("accepted"), runtimeId: null });
  const orphan = stale.flowApi.create({ source: "x", keyOf: String, prepare: prepareOk }).makeButton("100");
  await orphan.activate();
  assert.deepEqual(stale.toasts.at(-1), ["插件已更新，请刷新页面后重试", "failure"], "防止插件更新后误报「无法连接 himind」");
  assert.equal(stale.sent.length, 0, "防止断开的旧页面还去发请求");
});

test("保存流程：要等一会儿才准备好的（YouTube 等播放器要字幕），等的时候按钮就转圈、再点不再要；没准备好的提示完变回原样", async () => {
  const { flowApi, toasts, sent } = flowHarness({ reply: (message) => (message.type === "himind:collect" ? ok("accepted") : ok("ok")) });
  let release = null;
  let asked = 0;
  const flow = flowApi.create({ source: "youtube", keyOf: String, prepare: (id, action) => {
    asked += 1;
    return new Promise((resolve) => (release = () => resolve(id === "bad" ? { problem: "这个视频现在放不了，存不了" } : prepareOk(id, action))));
  } });
  const button = flow.makeButton("100");
  const first = button.activate();
  assert.equal(button.dataset.state, "loading", "防：等字幕那几秒按钮没反应，用户以为没点上");
  await button.activate();
  assert.equal(asked, 1, "防：等的时候再点又去要一回");
  release();
  await first;
  assert.equal(button.dataset.state, "saved");
  assert.equal(collects(sent).length, 1);
  const bad = flow.makeButton("bad");
  const second = bad.activate();
  release();
  await second;
  assert.equal(bad.dataset.state, "default", "防：没准备好的一直转圈");
  assert.deepEqual(toasts.at(-1), ["这个视频现在放不了，存不了", "notLoaded"]);
});

test("保存流程：himind 没开时提示带「打开 himind」；点了打开 himind，等它起来自动再存一次（待定 33）", async () => {
  let online = false;
  const reply = (message) => {
    if (!online) return { kind: "connection" };
    return message.type === "himind:collect" ? ok("accepted") : ok("ok");
  };
  const { flowApi, toasts, actions, opened, sent } = flowHarness({ reply });
  const flow = flowApi.create({ source: "x", keyOf: String, prepare: prepareOk, reconnect: { every: 5, within: 2000 } });
  const button = flow.makeButton("100");
  await button.activate();
  assert.equal(button.dataset.state, "failed");
  const open = actions.at(-1);
  assert.equal(open?.label, "打开 himind", "防止 himind 没开时只说连不上，用户不知道怎么办");
  const retrying = open.run();
  await new Promise((resolve) => setTimeout(resolve, 20));
  assert.deepEqual(plain(opened), ["himind://open"], "防止点了「打开 himind」没去打开");
  assert.deepEqual(toasts.at(-1), ["正在打开 himind", "waiting"], "防止点了以后没动静，用户以为没点上");
  assert.equal(button.dataset.state, "loading", "防止等 himind 起来时按钮还是红的");
  const before = collects(sent).length;
  online = true;
  await retrying;
  assert.equal(collects(sent).length, before + 1, "防止 himind 起来了还要用户再点一次保存");
  assert.equal(button.dataset.state, "saved");
  assert.deepEqual(toasts.at(-1), ["已保存 100", "success"]);
});

test("保存流程：点了「打开 himind」等不到它起来：停下来再说一回，还能再点", async () => {
  const { flowApi, toasts, actions, opened, sent } = flowHarness({ reply: () => ({ kind: "connection" }) });
  // 等 300 毫秒、每 1 毫秒问一次：只要问过不止一两回。原来只等 30 毫秒，CI 里几路同时跑、机器满时定时器慢，
  // 30 毫秒里只来得及问一两回（2026-12-02 #282 撞到）
  const flow = flowApi.create({ source: "x", keyOf: String, prepare: prepareOk, reconnect: { every: 1, within: 300 } });
  const button = flow.makeButton("100");
  await button.activate();
  await actions.at(-1).run();
  assert.equal(sent.filter((message) => message.type === "himind:collected" && message.payload.ids.includes("100")).length >= 3, true);
  assert.deepEqual(toasts.at(-1), ["仍无法连接 himind", "failure"], "防止一直转圈、一直等");
  assert.equal(button.dataset.state, "failed");
  assert.equal(actions.at(-1)?.label, "打开 himind", "防止等不到以后就没法再试");
  assert.equal(opened.length, 1);
});

test("保存流程：himind 卡住时每回要等一会儿才说没连上：照样按时间停，不按问了几回", async () => {
  const slow = () => new Promise((resolve) => setTimeout(() => resolve({ kind: "connection" }), 40));
  const { flowApi, toasts, actions, sent } = flowHarness({ reply: (message) => (message.type === "himind:collected" ? slow() : { kind: "connection" }) });
  const flow = flowApi.create({ source: "x", keyOf: String, prepare: prepareOk, reconnect: { every: 1, within: 60 } });
  const button = flow.makeButton("100");
  await button.activate();
  const started = Date.now();
  await actions.at(-1).run();
  assert.ok(Date.now() - started < 300, "防止后台卡住时一回回等下去，「正在打开」一挂好几分钟");
  assert.ok(sent.filter((message) => message.type === "himind:collected" && message.payload.ids.includes("100")).length <= 4);
  assert.deepEqual(toasts.at(-1), ["仍无法连接 himind", "failure"]);
});

test("保存流程：按钮出现后批量问 himind 哪些存过；别的标签页存好也变蓝", async () => {
  const { flowApi, sent, channels } = flowHarness({
    reply: (message) => ({ kind: "ok", data: { status: "ok", collected_ids: message.payload.ids.filter((id) => id === "2") } }),
  });
  const flow = flowApi.create({ source: "x", keyOf: String, prepare: prepareOk });
  const buttons = ["1", "2", "3"].map((id) => flow.makeButton(id));
  await new Promise((resolve) => setTimeout(resolve, 250));
  const checks = sent.filter((message) => message.type === "himind:collected");
  assert.deepEqual(checks.map((message) => message.payload.ids), [["1", "2", "3"]], "防止一条按钮问一次，或漏问");
  assert.deepEqual(buttons.map((button) => button.dataset.state), ["default", "saved", "default"], "防止刷新页面后存过的不显示蓝勾");
  channels[0].onmessage({ data: { type: "saved", ids: ["3"] } });
  assert.equal(buttons[2].dataset.state, "saved", "防止别的标签页存好后这里还是黑箭头");
});

test("保存流程：一页里两个来源的按钮轮着出现（GitHub 的项目主页和它的议题页），各涂各的（防：存过的项目被网页那一条画回没存）", async () => {
  const { flowApi, sent } = flowHarness({
    reply: (message) => ({ kind: "ok", data: { status: "ok", collected_ids: message.payload.source === "github" ? ["7"] : [] } }),
  });
  const project = flowApi.create({ source: "github", keyOf: String, prepare: prepareOk }).makeButton("7");
  await new Promise((resolve) => setTimeout(resolve, 250));
  assert.equal(project.dataset.state, "saved");
  const page = flowApi.create({ source: "web", keyOf: String, prepare: prepareOk }).makeButton("github.com/a/b/issues/3");
  await new Promise((resolve) => setTimeout(resolve, 250));
  assert.deepEqual([project.dataset.state, page.dataset.state], ["saved", "default"]);
  const asked = sent.filter((message) => message.type === "himind:collected").map(({ payload }) => [payload.source, ...payload.ids]);
  assert.deepEqual(asked, [["github", "7"], ["web", "github.com/a/b/issues/3"]], "各问各的，不拿项目编号去问网页");
});

test("保存流程：一条收藏包含好几条内容时，存好后全变蓝，后加载的同对话内容也是蓝勾", async () => {
  const conversation = { 103: "100", 105: "100", 106: "100" };
  const keyOf = (id) => conversation[id] || String(id);
  const { flowApi, sent } = flowHarness({
    reply: (message) => (message.type === "himind:collect" ? ok("accepted") : { kind: "ok", data: { status: "ok", collected_ids: [] } }),
  });
  const flow = flowApi.create({
    source: "x",
    keyOf,
    prepare: (id, action) => ({ ...prepareOk("100", action), key: "100", memberIds: ["100", "103", "105"] }),
  });
  const buttons = ["100", "103", "105", "200"].map((id) => flow.makeButton(id));
  await new Promise((resolve) => setTimeout(resolve, 250));
  assert.deepEqual(sent.filter((m) => m.type === "himind:collected").flatMap((m) => m.payload.ids).sort(), ["100", "103", "105", "200"], "防止只问评论自己、不问它所属的收藏");
  await buttons[1].activate();
  assert.deepEqual(buttons.map((button) => button.dataset.state), ["saved", "saved", "saved", "default"], "防止点评论存好后，主推文和推文串不变蓝，或别的对话也跟着变蓝");
  const later = flow.makeButton("106");
  assert.equal(later.dataset.state, "saved", "防止存好以后才滚出来的同对话评论显示黑箭头");
  await later.activate();
  assert.equal(sent.filter((m) => m.type === "himind:collect").at(-1).payload.action, "refresh", "防止点已存对话里的新评论又存成一条新收藏");
});

test("清单文件：列的每个脚本都在，而且是 Chrome 认的 UTF-8（不含非字符、落单的代理项）", () => {
  const manifest = JSON.parse(read("manifest.json"));
  const files = new Set([manifest.background.service_worker, ...manifest.content_scripts.flatMap((entry) => entry.js)]);
  for (const file of files) {
    const text = read(file); // 不在就读不出来，这里就报错
    const at = [...text].findIndex((char) => {
      const code = char.codePointAt(0);
      return (code >= 0xfdd0 && code <= 0xfdef) || (code & 0xfffe) === 0xfffe || (code >= 0xd800 && code <= 0xdfff);
    });
    assert.equal(at, -1, `防止 ${file} 里直接写着非字符：Chrome 当它不是 UTF-8，整个插件都装不上（2026-12-05 整页.js 撞过，要写成 \\u 转义）`);
  }
});

test("清单文件：插件图标 16、32、48、128 四档都在，每张真是写的那么大", () => {
  const manifest = JSON.parse(read("manifest.json"));
  assert.deepEqual(Object.keys(manifest.icons ?? {}), ["16", "32", "48", "128"], "防止少了哪一档：Chrome 拿别的档缩放，扩展菜单里的小图标发虚");
  for (const [size, file] of Object.entries(manifest.icons)) {
    const png = readFileSync(new URL(`../${file}`, import.meta.url)); // 不在就读不出来，这里就报错
    assert.equal(png.toString("latin1", 1, 4), "PNG", `防止 ${file} 不是 PNG`);
    const side = Number(size);
    assert.deepEqual([png.readUInt32BE(16), png.readUInt32BE(20)], [side, side], `防止 ${file} 和清单里写的 ${size} 不一样大：Chrome 照清单挑档，拿错大小的图缩出来发虚`);
  }
});
