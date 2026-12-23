import assert from "node:assert/strict";
import test from "node:test";
import * as xhs from "./仿小红书数据.mjs";
import { load, plain } from "./vm装载.mjs";

// 小红书笔记（小红书这条线第 02 张）：页面那一层答问（页面数据.js）、插件这一层认编号、要数据、拼包（笔记数据.js）。
// 两个脚本装进同一个隔离环境，共用一个假 document（同一个页面里的事件同步派发，和真浏览器一样）；放按钮在真浏览器里查（小红书端到端.sh）。
// 每条断言后面的话说明它防的是什么问题。

function setup(state = xhs.state()) {
  const context = load(["平台/小红书/页面数据.js", "通用/协议.js", "平台/小红书/笔记数据.js"], {
    URL, CustomEvent, document: new EventTarget(), window: { __INITIAL_STATE__: state },
  });
  return { note: context.HimindXhsNote, document: context.document };
}

test("认地址里的笔记编号：点开的那一层、搜索、作者主页、老的分享地址都认，别的页面不认", () => {
  const { note } = setup();
  const id = xhs.noteId;
  for (const url of [`https://www.xiaohongshu.com/explore/${id}?xsec_token=abc&xsec_source=pc_feed`, `https://www.xiaohongshu.com/discovery/item/${id}`,
    `https://www.xiaohongshu.com/search_result/${id}`, `https://www.xiaohongshu.com/user/profile/${xhs.userId}/${id}`]) {
    assert.equal(note.noteIdOf(url), id, `${url}（防：从这里点开的笔记没有按钮）`);
  }
  for (const url of ["https://www.xiaohongshu.com/explore", `https://www.xiaohongshu.com/user/profile/${xhs.userId}`,
    "https://www.xiaohongshu.com/explore/not-a-note", `https://www.xiaohongshu.com/board/${id}`]) {
    assert.equal(note.noteIdOf(url), null, `${url}（防：发现页、作者主页、专辑也放按钮）`);
  }
});

test("向页面那一层要这一篇：拿到笔记和已经加载的评论，分享凭证只交这一篇自己的；页面里没有的、编号写错的拿不到", () => {
  const { note, document } = setup();
  const data = plain(note.ask(document, xhs.noteId));
  assert.equal(data.note.noteId, xhs.noteId);
  assert.equal(data.comments.length, 2, "防：评论没跟着来");
  assert.equal(data.comments[0].subComments[0].content, "青岛的，傍晚去", "防：回复丢了");
  assert.equal(data.note.xsecToken, "note-token", "防：这一篇的分享凭证没交，原文链接打开要扫码");
  assert.ok(!JSON.stringify(data).includes("secret-token"), "防：作者、评论人的分享凭证也交给 himind");
  assert.equal(note.ask(document, "6a00000000000000000000ff"), null, "防：没有这一篇时拿错成别的一篇");
  assert.equal(note.ask(document, "<script>"), null);
});

test("页面那一层出错、页面没有笔记表时答「没有」，不抛到插件里", () => {
  const empty = setup({});
  assert.equal(empty.note.ask(empty.document, xhs.noteId), null);
  const broken = setup({ get note() { throw new Error("boom"); } });
  assert.equal(broken.note.ask(broken.document, xhs.noteId), null, "防：页面那一层一出错插件就跟着坏");
});

test("拼包：来源小红书、种类笔记、编号和网址是这一篇的，raw 是页面给的原样；提示带作者名", () => {
  const { note, document } = setup();
  const url = `https://www.xiaohongshu.com/explore/${xhs.noteId}?xsec_token=abc`;
  const prepared = plain(note.prepare(note.ask(document, xhs.noteId), xhs.noteId, "save", url, "2026-12-16T01:00:00.000Z"));
  assert.equal(prepared.key, xhs.noteId);
  assert.equal(prepared.payload.source, "xhs");
  assert.deepEqual(prepared.payload.root, { kind: "note", id: xhs.noteId, url: `https://www.xiaohongshu.com/explore/${xhs.noteId}` });
  assert.equal(prepared.payload.page_url, `https://www.xiaohongshu.com/explore/${xhs.noteId}`, "防：分享凭证跟着地址交出去");
  assert.equal(prepared.payload.raw.note.title, "虚构的海边日落");
  assert.equal(prepared.savedText, "已保存「虚构的博主」的笔记");
  assert.equal(note.prepare(note.ask(document, xhs.noteId), xhs.noteId, "refresh", url).payload.action, "refresh");
  assert.equal(prepared.payload.raw.note.xsecToken, "note-token", "防：这一篇自己带着分享凭证时换成了地址里的");
  const bare = plain(note.ask(document, xhs.noteId));
  delete bare.note.xsecToken;
  assert.equal(plain(note.prepare(bare, xhs.noteId, "save", url)).payload.raw.note.xsecToken, "abc", "防：这一篇没带凭证时原文链接打开要扫码");
  const plainUrl = `https://www.xiaohongshu.com/explore/${xhs.noteId}`;
  assert.equal(plain(note.prepare(bare, xhs.noteId, "save", plainUrl)).payload.raw.note.xsecToken, undefined, "防：哪里都没有时编一个");
});

test("拼不了的说清原因：页面里没有这一篇、视频还没加载出来、没有图", () => {
  const { note, document } = setup(xhs.state({ [xhs.noteId]: { note: xhs.note({ images: [] }), comments: [] } }));
  assert.equal(note.prepare(null, xhs.noteId, "save", "").problem, note.TEXT.missing, "防：被删、要登录的存成一条空的");
  const bare = xhs.note({ type: "video", clip: xhs.video({ streams: { EF4: [], EF5: [] } }) });
  assert.equal(note.prepare({ note: bare, comments: [] }, xhs.noteId, "save", "").problem, note.TEXT.noVideo, "防：存成一条没有视频的视频笔记");
  assert.equal(note.prepare({ note: xhs.note({ type: "video" }), comments: [] }, xhs.noteId, "save", "").problem, note.TEXT.noVideo);
  assert.equal(note.prepare(note.ask(document, xhs.noteId), xhs.noteId, "save", "").problem, note.TEXT.noImages);
});

test("视频笔记（第 06 张）照图文一样拼：video 原样交给后台，后台照它挑那一档", () => {
  const { note, document } = setup();
  const prepared = note.prepare(note.ask(document, xhs.videoId), xhs.videoId, "save", `https://www.xiaohongshu.com/explore/${xhs.videoId}`);
  assert.equal(prepared.problem, undefined, "防：视频笔记还被挡着");
  const sent = prepared.payload.raw.note;
  assert.equal(sent.type, "video");
  assert.deepEqual(Object.keys(sent.video.media.stream), ["EF4", "EF5", "EF6"], "防：页面那一层把视频那块丢了");
  assert.equal(sent.video.media.stream.EF5[0].backupUrls[0], "http://sns-bak-v1.xhscdn.com/stream/fake/hevc-720.mp4");
  assert.equal(sent.imageList.length, 1, "封面跟着交");
});
