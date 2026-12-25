import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { plain } from "./vm装载.mjs";
import { page, rest } from "./哔哩哔哩装载.mjs";

// 存哔哩哔哩视频时带上正在看的那一集的字幕（哔哩哔哩这条线第 08 张）：页面那一层顺手记下网页自己要来的单子（字幕单子.js），
// 插件这一层挑一种、把那一份要回来（字幕.js），拼进 raw.captions（视频数据.js）。单子、字幕的样子照 2026-12-24 真页面上看到的，内容全是编的。

const samples = JSON.parse(readFileSync(new URL("../../app/Tests/Samples/BiliCollect.json", import.meta.url), "utf8"));
const LIST = "https://api.bilibili.com/x/player/wbi/v2?aid=102&cid=";
const LINES = samples.parts.raw.captions.lines;
const FAST = { wait: 30, step: 10 };

const track = (lan, extra = {}) => ({ id: 1, lan, lan_doc: lan, type: lan.startsWith("ai-") ? 1 : 0, ai_type: 0, ai_status: 2, is_lock: false,
  subtitle_url: `//aisubtitle.hdslb.com/bfs/ai_subtitle/prod/102${lan}?auth_key=made-up`, ...extra });
/** 网页要来的那份单子：真页面上还有很多别的字段 */
const list = (cid, tracks, login = false) => ({ code: 0, message: "0", data: { aid: 102, bvid: "BV1Fake00002", cid, page_no: 2,
  need_login_subtitle: login, subtitle: { allow_submit: false, lan: "", lan_doc: "", subtitles: tracks } } });
/** 字幕文件：每句还带着编号、位置 */
const file = (lines) => ({ font_size: 0.4, type: "AIsubtitle", lang: "zh", version: "v1",
  body: lines.map((line, index) => ({ ...line, sid: index + 1, location: 2, music: 0 })) });

/** 网页自己要过 cid 那一集的单子以后，存的时候带到什么；asked 记着向外面要了哪份字幕、带没带登录 */
async function read(tracks, { login = false, cid = 2002, want = cid, reply = file(LINES) } = {}) {
  const { context, document, captions } = page({ answers: () => list(cid, tracks, login) });
  await context.fetch(`${LIST}${cid}`);
  await rest();
  const asked = [];
  const fetcher = async (url, options) => {
    asked.push([url, options.credentials]);
    if (reply instanceof Error) throw reply;
    return { json: async () => reply };
  };
  return { got: plain(await captions.read(document, want, { ...FAST, fetcher })), asked };
}

test("听出来的那一份：照网页给的地址要回来，不带登录；每句只留时间和字（防：把带签名的地址、用不上的几样往上交）", async () => {
  const { got, asked } = await read([track("ai-zh")]);
  assert.deepEqual(got, { state: "have", uploader: false, lines: LINES });
  assert.deepEqual(asked, [["https://aisubtitle.hdslb.com/bfs/ai_subtitle/prod/102ai-zh?auth_key=made-up", "omit"]]);
});

test("单子里有机器翻的：不管排在哪都不要，只存听出来的原文（防：存成机器翻的英文）", async () => {
  const machine = ["ai-en", "ai-ja", "ai-es"].map((lan) => track(lan, { ai_type: 1 }));
  const { asked } = await read([...machine, track("ai-zh")]);
  assert.deepEqual(asked.map(([url]) => url.match(/102([\w-]+)/)[1]), ["ai-zh"]);
  assert.deepEqual((await read(machine)).got, { state: "none" });
});

test("UP 主自己传的：和听出来的是同一种语言就用 UP 主的，别的语言的不顶替原文；只有 UP 主传的先要简体中文（防：中文视频存成英文字幕）", async () => {
  const chosen = async (...languages) => {
    const { got, asked } = await read(languages.map((lan) => track(lan)));
    return [asked[0][0].match(/102([\w-]+)/)[1], got.uploader];
  };
  assert.deepEqual(await chosen("ai-zh", "en-US", "zh-CN"), ["zh-CN", true]);
  assert.deepEqual(await chosen("en-US", "ai-zh"), ["ai-zh", false]);
  assert.deepEqual(await chosen("zh-Hant", "en-US", "zh-Hans"), ["zh-Hans", true]);
  assert.deepEqual(await chosen("en-US"), ["en-US", true]);
});

test("没带到的三种分开：真没有、网页没登录、没读到（单子没记下、没有地址、要不回来、不像样）（防：没登录的说成没有字幕，用户不知道登录就有）", async () => {
  assert.deepEqual((await read([])).got, { state: "none" });
  assert.deepEqual((await read([], { login: true })).got, { state: "login" });
  assert.deepEqual((await read([track("ai-zh")], { reply: file([{ from: 0, to: 1, content: " " }]) })).got, { state: "none" });
  assert.deepEqual((await read([track("ai-zh", { subtitle_url: "" })])).got, { state: "unread" });
  assert.deepEqual((await read([track("ai-zh")], { reply: new Error("断网了") })).got, { state: "unread" });
  assert.deepEqual((await read([track("ai-zh")], { reply: { code: -400 } })).got, { state: "unread" });
});

test("换到下一条、下一集，网页还没要来新的单子：等一会儿，等不到算没读到，不拿上一集的顶上（防：带上上一条的字幕）", async () => {
  const { got, asked } = await read([track("ai-zh")], { cid: 2001, want: 2002 });
  assert.deepEqual([got, asked], [{ state: "unread" }, []]);
  const { context, document, captions } = page({ answers: () => list(2002, []) });
  setTimeout(() => void context.fetch(`${LIST}2002`), 15);
  assert.deepEqual(plain(await captions.read(document, 2002, { wait: 400, step: 10 })), { state: "none" });
});

test("拼进收件请求：写明是第几集；没带到的提示条接着说怎么补上，真没有的不说；封面上存的不写（防：一句「没有字幕」把三种混在一起）", () => {
  const { video, captions } = page();
  const { captions: _, ...raw } = samples.parts.raw;
  const prepare = (state, url = samples.parts.page_url) =>
    plain(video.prepare(raw, "BV1Fake00002", "save", url, "", { captions: state, notes: captions.TEXT }));
  const have = prepare({ state: "have", uploader: false, lines: LINES });
  assert.deepEqual(have.payload.raw, samples.parts.raw);
  assert.deepEqual([have.savedText, have.updatedText], ["已保存「虚构的木匠」的视频", "已重新抓取这个视频"]);
  assert.equal(prepare({ state: "none" }).savedText, "已保存「虚构的木匠」的视频");
  assert.equal(prepare({ state: "login" }).savedText, "已保存「虚构的木匠」的视频，登录哔哩哔哩后重新抓取可带上字幕");
  assert.equal(prepare({ state: "unread" }).updatedText, "已重新抓取这个视频，未获取到字幕，请稍后重新抓取");
  const cover = prepare(null, "https://www.bilibili.com/");
  assert.deepEqual(["captions" in cover.payload.raw, "page" in cover.payload.raw], [false, false]);
});
