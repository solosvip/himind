import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { plain } from "./vm装载.mjs";
import { page, rest } from "./哔哩哔哩装载.mjs";

// 哔哩哔哩这一集的播放地址（哔哩哔哩这条线第 06 张）：页面那一层顺手记下（播放地址.js），问了照集的编号给（页面数据.js），
// 插件这一层只在正开着这条视频时单独一格交上去（视频数据.js、协议.js）。地址全是编的。

const samples = JSON.parse(readFileSync(new URL("../../app/Tests/Samples/BiliCollect.json", import.meta.url), "utf8"));
const PARTS = "https://www.bilibili.com/video/BV1Fake00002";
const REPLY = "https://api.bilibili.com/x/player/wbi/playurl?bvid=BV1Fake00002&cid=";

const file = (cid, id, host = "upos-sz-mirrorfake.bilivideo.com") => `https://${host}/upgcxcode/${cid}/${cid}_nb2-1-${id}.m4s?deadline=1&mid=7`;
/** 哔哩哔哩回的那一份：真页面上还有很多别的字段 */
const reply = (cid) => ({ code: 0, message: "0", data: {
  quality: 80, accept_quality: [120, 80, 64], timelength: 1000,
  dash: { duration: 1, dolby: { type: 0, audio: null }, flac: null,
    video: [{ id: 80, baseUrl: file(cid, 30080), base_url: file(cid, 30080), backupUrl: [file(cid, 30080, "b.bilivideo.com")],
      codecs: "avc1.640028", width: 1920 }],
    audio: [{ id: 30280, base_url: file(cid, 30280), backup_url: null, codecs: "mp4a.40.2" }] } } });
const given = (cid) => ({ cid, accept: [120, 80, 64],
  video: [{ id: 80, codecs: "avc1.640028", urls: [file(cid, 30080), file(cid, 30080, "b.bilivideo.com")] }],
  audio: [{ id: 30280, codecs: "mp4a.40.2", urls: [file(cid, 30280)] }] });

/** 装好脚本的页面，加一句「照集的编号要播放地址」 */
function player(options) {
  const { context, document, video } = page(options);
  return { context, video, play: (cid) => plain(video.ask(document, { play: cid }).play) };
}

test("网页自带的那一份：编号对得上才给，只带挑清晰度要用的几样（防：没刷新就换了一条，把上一条的画面当成这一条的）", () => {
  const { play } = player({ inPage: reply(2001) });
  assert.deepEqual(play(2001), given(2001));
  assert.equal(play(2002), null);
  assert.equal(player().play(2001), null);
});

test("换集以后网页自己去要来的也认，fetch、XMLHttpRequest 两种要法都行，网页照样读得到自己的回话（防：换集以后下成上一集；把网页的回话读掉）", async () => {
  const { context, play } = player({ inPage: reply(2001), answers: (url) => reply(Number(new URL(url).searchParams.get("cid"))) });
  const answer = await context.fetch(`${REPLY}2002`);
  assert.equal((await answer.json()).data.dash.video[0].id, 80);
  await rest();
  assert.deepEqual(play(2002), given(2002));
  for (const [cid, type] of [[2003, ""], [2004, "json"]]) {
    const request = new context.XMLHttpRequest();
    request.responseType = type;
    request.open("GET", `${REPLY}${cid}`);
    request.send();
    assert.deepEqual(play(cid), given(cid), type);
  }
  assert.deepEqual(play(2001), given(2001), "自带的那一份还在");
});

test("别的请求不看；回话不像样、要不到都不出声（防：读坏网页自己的请求）", async () => {
  const odd = { "/x/web-interface/view": reply(2002), "/x/player/wbi/playurl": { code: -403, data: null } };
  const { context, play } = player({ answers: (url) => {
    if (url.includes("cid=9")) throw new Error("断网了");
    return odd[new URL(url).pathname];
  } });
  await context.fetch("https://api.bilibili.com/x/web-interface/view?cid=2002");
  await context.fetch(`${REPLY}2002`);
  await assert.rejects(context.fetch(`${REPLY}9`), /断网了/);
  await rest();
  assert.equal(play(2002), null);
});

test("只记最近几集（防：一个页面开一天、换几百条，地址越攒越多）", async () => {
  const { context, play } = player({ answers: (url) => reply(Number(new URL(url).searchParams.get("cid"))) });
  for (let cid = 1; cid <= 9; cid += 1) await context.fetch(`${REPLY}${cid}`);
  await rest();
  assert.deepEqual([play(1), play(2)?.cid, play(9)?.cid], [null, 2, 9]);
});

test("交给 himind：只在正开着这条视频时要在看的那一集，单独一格；原始数据里一个地址都没有（防：带账号的地址存进资料库）", () => {
  const { video } = player();
  const { raw } = samples.parts;
  const at = (url) => plain(video.watching(raw, "BV1Fake00002", url));
  assert.deepEqual(at(`${PARTS}?p=2`), { page: 2, cid: 2002 });
  assert.deepEqual(at(`${PARTS}?p=9`), { page: 9, cid: 0 }, "没有的那一集：没有编号，不去问");
  assert.deepEqual([at("https://www.bilibili.com/"), at("https://www.bilibili.com/video/BV1Fake00001")], [null, null], "封面上存的、开着别的视频");
  const prepare = (url, play) => plain(video.prepare(raw, "BV1Fake00002", "save", url, "", { play })).payload;
  const payload = prepare(`${PARTS}?p=2`, given(2002));
  assert.deepEqual(payload.play, { page: 2, ...given(2002) });
  assert.equal(JSON.stringify(payload.raw).includes("bilivideo"), false);
  assert.deepEqual(["play" in prepare(PARTS, null), "play" in prepare("https://www.bilibili.com/", given(2002))], [false, false]);
});
