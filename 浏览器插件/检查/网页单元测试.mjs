// 普通网页认同一条（网页这条线第 02 张）：和后台的 WebLink.swift 照同一份样例核对，两边认得不一样就会存成两份、蓝勾也对不上。
// 取正文要真的网页（元素量得出大小、看得见的字），在 网页端到端.sh 里看。
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { load, plain, read } from "./vm装载.mjs";

const { linkOf } = load(["平台/网页/网址.js"], { URL }).HimindWebLink;
const { links } = JSON.parse(readFileSync(new URL("../../app/Tests/Samples/WebLinks.json", import.meta.url), "utf8"));

test("认网址：去掉跟踪的尾巴和页内锚点，单页网站的地址留着，和后台一样", () => {
  assert.ok(links.length > 8);
  for (const { address, key, url, host } of links) {
    assert.deepEqual(plain(linkOf(address)), key === null ? null : { key, url, host }, address);
  }
  assert.equal(linkOf("不是网址"), null);
});

test("小圆钮放哪：有自己保存按钮的平台和本机都不放，哔哩哔哩的首页、搜索、动态、UP 主空间照放（那里的按钮在每张封面、每条动态上，存的不是这一页）；取正文的那一份不在平时装的里面", () => {
  const manifest = JSON.parse(read("manifest.json"));
  const [web, ...others] = manifest.content_scripts.filter((entry) => entry.matches.includes("https://*/*"));
  assert.equal(others.length, 0);
  const site = (pattern) => pattern.split("/")[2];
  const taken = manifest.content_scripts.filter((entry) => entry !== web && entry.js.includes("通用/保存按钮.js")).flatMap((entry) => entry.matches).map(site);
  assert.ok(taken.length > 6);
  const away = new Set(web.exclude_matches.map(site));
  const kept = ["search.bilibili.com", "t.bilibili.com", "space.bilibili.com"];
  assert.ok(kept.every((one) => taken.includes(one)));
  for (const one of [...taken, "localhost", "127.0.0.1", "[::1]"].filter((one) => !kept.includes(one))) assert.ok(away.has(one), `${one} 上不该有小圆钮`);
  const bili = web.exclude_matches.filter((one) => one.includes("bilibili.com")).map((one) => one.replace("https://", ""));
  assert.deepEqual(bili, ["www.bilibili.com/video/*", "www.bilibili.com/bangumi/*", "www.bilibili.com/cheese/*", "www.bilibili.com/opus/*",
    "www.bilibili.com/read/cv*", "live.bilibili.com/*"]);
  assert.ok(!web.js.some((file) => file.includes("第三方") || file.includes("正文")), "平时不读网页，点了才放进去");
  assert.ok(!web.all_frames, "网页里嵌的框不放");
});

test("GitHub 用小圆钮：怎么认项目主页那一份装在小圆钮前面、同一时候装，小圆钮一出来就认得（防：先认成了网页）", () => {
  const { content_scripts: groups } = JSON.parse(read("manifest.json"));
  const github = groups.findIndex((entry) => entry.js.includes("平台/GitHub/项目.js"));
  const web = groups.findIndex((entry) => entry.js.includes("平台/网页/小圆钮.js"));
  assert.ok(github >= 0 && github < web);
  assert.equal(groups[github].run_at, groups[web].run_at);
  assert.deepEqual(groups[github].matches, ["https://github.com/*"]);
  assert.ok(!groups[web].exclude_matches.some((one) => one.includes("github.com")));
});

const { names } = load(["平台/网页/名字.js"]).HimindWebNames;
const named = (tab, { given, found = {}, declared = [], headings = [], host, path } = {}) =>
  plain(names({ tab, given, found, declared, headings, host, path }));

test("标题：分享用的标题全站一个样的（claude.ai 的 Artifact），用标签页上的，应用名里写的这篇标题不当网站名", () => {
  const page = { given: "Made Artifact", found: { title: "Made Artifact", site: "编的示意图" }, declared: ["", "", "编的示意图"] };
  assert.deepEqual(named("编的示意图", page), { title: "编的示意图", site: "", generic: true });
  assert.deepEqual(named("编的示意图 | Made", page), { title: "编的示意图", site: "Made", generic: true }, "通用标题里带着的那截是网站名的尾巴");
  assert.deepEqual(named("编的示意图 | 别的字", page), { title: "编的示意图 | 别的字", site: "编的示意图", generic: true }, "认不出的尾巴不去掉");
  assert.equal(named("编的示意图", { ...page, headings: ["Made"] }).title, "编的示意图", "只写着网站名的大标题不算对得上");
});

test("标题：分享用的标题和标签页、大标题对得上的照旧", () => {
  const titled = (given) => ({ given, found: { title: given }, declared: ["某某派"] });
  assert.deepEqual(named("一篇编的 - 某某派", titled("一篇编的")), { title: "一篇编的", site: "某某派" });
  assert.deepEqual(named("一篇编的 | 某某派", titled("一篇，编的！")), { title: "一篇，编的！", site: "某某派" }, "只差标点的是一回事");
  assert.deepEqual(named("某某派", { ...titled("一篇编的长文章"), headings: ["一篇编的长文章"] }), { title: "一篇编的长文章", site: "某某派" });
  assert.deepEqual(named("Home", titled("一篇编的")), { title: "一篇编的", site: "某某派" }, "标签页上只是占位词的不用");
});

test("网站名：建站模板没改掉的占位词不当名字，改用标题末尾那一截", () => {
  const page = { declared: ["", "", "Title"], headings: ["一篇编出来的文章"] };
  assert.deepEqual(named("一篇编出来的文章-某某网", page), { title: "一篇编出来的文章", site: "某某网" });
  for (const word of ["App", "React App", "Untitled", "Home Page", "Site Title", "website"]) {
    assert.equal(named("没有大标题的一页", { declared: [word] }).site, "", word);
  }
  assert.equal(named("一页", { declared: ["Title Nine"] }).site, "Title Nine", "名字里带着这些词的照旧");
});

test("标题：末尾粘着网站名的去掉，网页没有大标题、网站把口号写进名字里也认得", () => {
  assert.deepEqual(named("早报：两件编的事 - 某某派", { declared: ["某某派 - 高品质生活指南"] }), { title: "早报：两件编的事", site: "某某派" });
  assert.deepEqual(named("A made-up post | The Paper", { declared: ["The Paper"], headings: ["A made-up post"] }),
    { title: "A made-up post", site: "The Paper" });
  assert.equal(named("某某派", { declared: ["某某派"] }).title, "某某派", "标题就是网站名的不能去空");
  assert.equal(named("我为什么离开某某派", { declared: ["某某派"] }).title, "我为什么离开某某派", "没隔开的是标题里的字");
});

test("标题：网站把正文接在标题后面的，只要网页上的大标题", () => {
  const head = "转行能干什么？我试了一下（被迫）";
  assert.deepEqual(named(`${head}背景介绍 我大概是前年毕业的，今年刚好 - 某某社区`, { headings: [head] }), { title: head, site: "某某社区" });
  assert.equal(named("某某派年度征文开始了", { headings: ["某某派"] }).title, "某某派年度征文开始了", "大标题是网站名");
  assert.equal(named("Open Weights models are here", { headings: ["Open Weights"] }).title, "Open Weights models are here", "英文接着写的是一句话");
  assert.equal(named(`${head}背景介绍`, { headings: [head, "另一个大标题"] }).title, `${head}背景介绍`, "有几个大标题的不猜");
});

test("标题和网站名认反了的（认正文的那一份把前后两截认反）：和网址对得上的那一截才是网站名", () => {
  // 第 263 张：存模型页，标题成了「Hugging Face」，网站名成了仓库名
  const page = {
    given: "someone/paper-boat · Hugging Face",
    found: { title: "Hugging Face", site: "someone/paper-boat" },
    headings: ["someone / paper-boat Like 3", "paper-boat"],
    host: "huggingface.co",
    path: "/someone/paper-boat",
  };
  const right = { title: "someone/paper-boat", site: "Hugging Face", owner: "someone" };
  assert.deepEqual(named(page.given, page), right);
  const set = "someone/paper-boat · Datasets at Hugging Face";
  assert.deepEqual(named(set, { ...page, given: set, path: "/datasets/someone/paper-boat", found: {} }), right, "末一截多说了几个字的");
  const front = named("Paper Hub - someone/paper-boat", { host: "www.paperhub.com", path: "/someone/paper-boat" });
  assert.deepEqual(front, { title: "someone/paper-boat", site: "Paper Hub", owner: "someone" }, "网站名写在前面的");
  const plainOne = named("折一只纸船 | Paper Hub", { found: { title: "折一只纸船" }, host: "paperhub.com" });
  assert.deepEqual(plainOne, { title: "折一只纸船", site: "Paper Hub" }, "本来没认反的，网站名也认得出");
  assert.deepEqual(named("折一只纸船 - 手工", { host: "paperhub.com" }), { title: "折一只纸船 - 手工", site: "" }, "两截都对不上网址的不猜");
  assert.equal(named("someone/paper-boat", { host: "paperhub.com", path: "/blog/7" }).owner, undefined, "网址里没有的，不当是作者");
});

test("标题和网站名：原来认得对的照旧", () => {
  assert.deepEqual(named("周刊（第 4 期）：编的 - 某人的日志", { headings: ["周刊（第 4 期）：编的"] }), { title: "周刊（第 4 期）：编的", site: "某人的日志" });
  assert.deepEqual(named("文章 - 栏目 - 网站", { headings: ["文章"] }), { title: "文章", site: "网站" });
  assert.deepEqual(named("How to Do Things"), { title: "How to Do Things", site: "" });
  assert.deepEqual(named("下一篇", { found: { site: "某人", author: "某人" } }), { title: "下一篇", site: "" }, "作者不当网站名");
});
