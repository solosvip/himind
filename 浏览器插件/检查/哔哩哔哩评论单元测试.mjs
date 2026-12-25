import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { plain } from "./vm装载.mjs";
import { page, rest } from "./哔哩哔哩装载.mjs";
import { commentReply } from "./仿哔哩哔哩评论.mjs";

// 存哔哩哔哩的视频、动态、专栏时带上网页上已经显示出来的评论（哔哩哔哩这条线第 09 张）：页面那一层顺手记下网页自己要来的（评论.js），
// 不替用户往下翻；插件那一层照这一条归在哪一处（type、oid）问出来，拼进 raw.comments（视频数据.js、图文数据.js）。
// 接口回的样子照 2026-12-24 真页面上看到的，点开回复的那一份照公开的写法；内容全是编的（app/Tests/Samples/BiliCollect.json 的 comments，后台检查照同一份）。

const samples = JSON.parse(readFileSync(new URL("../../app/Tests/Samples/BiliCollect.json", import.meta.url), "utf8"));
const VIDEO = { type: 1, oid: "102" };
const API = "https://api.bilibili.com/x/v2/reply/";
const at = (path, { type, oid } = VIDEO, more = "") => `${API}${path}?type=${type}&oid=${oid}${more}`;
const scroll = (thread) => at("wbi/main", thread);

/** 网页照先后要过这几个地址以后；answers 不给就回仿接口的 */
async function seen(addresses, answers = (url) => commentReply(new URL(url))) {
  const { context, document, video } = page({ answers });
  for (const one of addresses) {
    await context.fetch(one);
    await rest();
  }
  return { video, of: (thread = VIDEO) => plain(video.ask(document, { comments: thread }).comments) };
}
const ids = (comments) => comments.list.map((one) => [one.rpid, one.replies.map((reply) => reply.rpid)]);

test("滚到评论区、点开一条的回复：记下的和后台样例一样，置顶的在最前；看的人点没点过赞、会员、表情图不带（防：把看的人是谁交上去）", async () => {
  const { of } = await seen([scroll(), at("wbi/main", VIDEO, "&next=2"), at("reply", VIDEO, "&root=7002&pn=1&ps=10")]);
  assert.deepEqual(of(), samples.comments);
});

test("没点开回复的：只有网页先带出来的那一条，一共几条照实记（防：说成都存了）", async () => {
  const { of } = await seen([scroll()]);
  assert.deepEqual(ids(of()), [["7001", []], ["7002", ["7004"]], ["7003", []]]);
  assert.deepEqual([of().total, of().list[1].rcount], [9, 3]);
});

test("换一种排序又从头要一遍：不记两份，先看到的排前面；赞数换成新的，点开过的回复还在（防：同一条评论存好几遍、点开的回复没了）", async () => {
  const again = (url) => {
    const reply = commentReply(new URL(url));
    if (!url.includes("mode=2")) return reply;
    reply.data.replies = reply.data.replies.reverse().map((one) => ({ ...one, like: one.like + 100, replies: null }));
    return reply;
  };
  const { of } = await seen([scroll(), at("reply", VIDEO, "&root=7002"), at("wbi/main", VIDEO, "&mode=2")], again);
  assert.deepEqual(ids(of()), [["7001", []], ["7002", ["7004", "7005"]], ["7003", []]]);
  assert.deepEqual(of().list.map((one) => one.like), [126, 134, 100]);
});

test("换到下一条：各记各的，没滚到评论区的那一条没有；十八位的编号照原样认，差一点的不混（防：带上上一条视频的评论；编号读成数字，两条动态认成一条）", async () => {
  const [one, other] = ["900000000000000002", "900000000000000003"].map((oid) => ({ type: 17, oid }));
  const { of } = await seen([scroll(), scroll(one)]);
  assert.deepEqual([of()?.list.length, of(one)?.list.length, of(other), of({ type: 1, oid: "103" }), of({ type: 11, oid: "102" })], [3, 3, null, null, null]);
});

test("没有这一条归在哪、回话不像样、一条都没有的：当没翻到，不出错（防：存不了；拿空的盖掉上一回的）", async () => {
  const replies = [{ code: -352, data: null }, { code: 0, data: { cursor: { all_count: 0 }, replies: null, top_replies: null } }, { code: 0, data: null }, 7];
  for (const reply of replies) assert.equal((await seen([scroll()], () => reply)).of(), null, JSON.stringify(reply));
  const { of } = await seen([scroll()]);
  assert.deepEqual([of({ type: 1, oid: "" }), of({ oid: "102" }), of({ type: undefined, oid: "undefined" })], [null, null, null]);
});

test("一页里开过很多条：只留最近几条的（防：页面开一天，记着几百条的评论）", async () => {
  const threads = [1, 2, 3, 4, 5].map((n) => ({ type: 1, oid: String(n) }));
  const { of } = await seen(threads.map(scroll));
  assert.deepEqual(threads.map((thread) => of(thread) !== null), [false, true, true, true, true]);
});

test("拼进收件请求：视频照 aid 问；一条都没翻到的不写这一格；封面上存的没打开那一条，不带（防：封面上存的带上正开着的那条的评论）", () => {
  const { video } = page();
  const { raw, page_url: url } = samples.parts;
  const prepare = (comments, from = url) => plain(video.prepare(raw, "BV1Fake00002", "save", from, "", { comments })).payload.raw;
  assert.deepEqual(plain(video.threadOf({ videoData: { aid: 102 } })), VIDEO);
  assert.deepEqual(prepare(samples.comments).comments, samples.comments);
  assert.deepEqual(["comments" in prepare(null), "comments" in prepare(samples.comments, "https://www.bilibili.com/")], [false, false]);
});
