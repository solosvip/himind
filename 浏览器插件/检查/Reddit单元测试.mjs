import assert from "node:assert/strict";
import test from "node:test";
import { load } from "./vm装载.mjs";

// Reddit 帖子（Reddit这条线第 02 张）：认帖子页地址里的编号、问存过没有用的地址、Reddit 那种时间写法转毫秒。
// 从页面上读帖子、评论、图和视频要真的 shreddit-post（shadow、XMLSerializer），在真浏览器里查（Reddit端到端.sh）。
// 每条断言后面的话说明它防的是什么问题。
function reddit() {
  const context = load(["通用/协议.js"], { URL, CSS: { escape: (text) => text } });
  context.HimindRedditOriginals = { of: () => null };
  return load(["平台/Reddit/帖子数据.js"], context).HimindRedditPost;
}

test("帖子页地址里的编号：版块里的、个人主页上发的都认，别的页面不认", () => {
  const post = reddit();
  assert.equal(post.directOf("https://www.reddit.com/r/MadeUpModels/comments/1fake01/made_up_title/"), "1fake01");
  assert.equal(post.directOf("https://www.reddit.com/r/MadeUpModels/comments/1fake01/"), "1fake01", "防：地址后面没有标题那段时认不出");
  assert.equal(post.directOf("https://www.reddit.com/user/someone/comments/1abc2de/my_post/?share_id=x"), "1abc2de", "防：个人主页上发的帖子认不出");
  assert.equal(post.directOf("https://www.reddit.com/r/MadeUpModels/comments/1fake01/comment/1fakecomment0/"), "1fake01", "防：点开一条评论的地址认成评论编号");
  for (const url of ["https://www.reddit.com/r/MadeUpModels/", "https://www.reddit.com/", "https://www.reddit.com/r/MadeUpModels/comments/", "not a url"]) {
    assert.equal(post.directOf(url), null, `防：列表、首页当成帖子页（${url}）`);
  }
});

test("问存过没有用的地址：去掉 ?、#，同一篇从哪里点进来都一样", () => {
  const post = reddit();
  assert.equal(post.pageUrl("https://www.reddit.com/r/MadeUpModels/comments/1fake01/guys/?utm_source=share#lightbox"),
    "https://www.reddit.com/r/MadeUpModels/comments/1fake01/guys/");
  assert.equal(post.pageUrl("not a url"), "");
});

test("Reddit 的时间（微秒、时区不带冒号）转成毫秒；读不懂的是 null", () => {
  const post = reddit();
  assert.equal(post.millis("2026-12-15T15:18:11.608000+0000"), Date.UTC(2026, 11, 15, 15, 18, 11, 608), "防：微秒、+0000 让 Date 读不懂");
  assert.equal(post.millis("2026-12-15T15:18:11+08:00"), Date.UTC(2026, 11, 15, 7, 18, 11), "防：带冒号的时区、没有小数的读错");
  assert.equal(post.millis("2026-12-15T15:18:11.6Z"), Date.UTC(2026, 11, 15, 15, 18, 11, 600));
  for (const text of ["", "2 days ago", null, "2026-12-15"]) assert.equal(post.millis(text), null, `防：读不懂的瞎填一个时间（${text}）`);
});

test("页面上没有这一篇（还没画出来、换了页）：不拼请求，说稍等再点", () => {
  const post = reddit();
  const doc = { querySelector: () => null };
  assert.deepEqual({ ...post.prepare(doc, "1fake01", "save", "https://www.reddit.com/r/x/comments/1fake01/", "2026-12-17T00:00:00Z") },
    { problem: post.TEXT.missing });
});

/** 一篇假的 shreddit-post：只有属性和亮处的几个槽，够 prepare 读 */
function fakePost(attrs, slots = []) {
  const all = {
    id: "t3_1fake07", "post-title": "A made-up post", author: "made_up_maker", "created-timestamp": "2026-12-15T12:18:11.608000+0000",
    permalink: "/r/MadeUpModels/comments/1fake07/a_madeup_post/", "post-type": "text", "subreddit-prefixed-name": "r/MadeUpModels", ...attrs,
  };
  const post = {
    getAttribute: (name) => all[name] ?? null,
    hasAttribute: (name) => name in all,
    querySelector: (selector) => (slots.some((slot) => selector.includes(`'${slot}'`)) ? {} : null),
    querySelectorAll: () => [],
  };
  return { querySelector: (selector) => (selector.startsWith("shreddit-post") ? post : null), querySelectorAll: () => [] };
}
const LIST = "https://www.reddit.com/r/MadeUpModels/";
const raw = (prepared) => JSON.parse(JSON.stringify(prepared.payload.raw.post));

test("删了、移除了（第 07 张）：各说一句不同的原因，不存；别的状态照常存", () => {
  const post = reddit();
  const problem = (attrs, slots) => post.prepare(fakePost(attrs, slots), "1fake07", "save", LIST, "2026-12-18T00:00:00Z").problem ?? null;
  assert.equal(problem({ deleted: "" }), post.TEXT.deleted, "防：查的是不存在的 is-deleted，作者删了的照样存成一篇空帖子");
  assert.equal(problem({ "item-state": "DELETED" }), post.TEXT.deleted);
  assert.equal(problem({}, ["post-removed-banner"]), post.TEXT.removed, "防：版主移除的存成一篇空帖子");
  for (const state of [{ "moderation-verdict": "MOD_REMOVED" }, { "item-state": "REMOVED" }, { "item-state": "SPAMMED" }]) {
    assert.equal(problem(state), post.TEXT.removed, `防：移除的写法认不出（${JSON.stringify(state)}）`);
  }
  assert.notEqual(post.TEXT.deleted, post.TEXT.removed, "防：删了和移除说同一句");
  for (const state of [{ "item-state": "UNMODERATED" }, { "item-state": "APPROVED", "moderation-verdict": "" }]) {
    assert.equal(problem(state), null, `防：正常的帖子被当成移除了（${JSON.stringify(state)}）`);
  }
});

test("转帖（第 07 张）：交原帖的地址和版块，存成链接帖；原帖地址读不懂的不当转帖", () => {
  const post = reddit();
  const read = (href) => raw(post.prepare(fakePost({ "post-type": "crosspost", "is-crosspost": "", "content-href": href }), "1fake07", "save", LIST, "x"));
  const want = "https://www.reddit.com/r/OtherBoard/comments/1orig01/the_original/";
  assert.deepEqual([read("/r/OtherBoard/comments/1orig01/the_original/").link, read("/r/OtherBoard/comments/1orig01/the_original/").crosspost],
    [want, "r/OtherBoard"], "防：页面上写的是 /r/… 这种站内地址，没拼成完整地址");
  assert.equal(read(`${want}?utm_source=share`).link, want, "防：完整地址带的 ? 跟着存进去");
  assert.equal(read("/user/someone/comments/1orig02/mine/").crosspost, "u/someone", "防：转的是个人主页上发的，版块写错");
  for (const href of ["https://example.com/r/x/comments/1orig01/", "/r/OtherBoard/", ""]) {
    const found = read(href);
    assert.ok(!("link" in found) && !("crosspost" in found), `防：别的网站、不是帖子的地址当成原帖（${href}）`);
  }
});
