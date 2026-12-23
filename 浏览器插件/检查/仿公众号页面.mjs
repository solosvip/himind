#!/usr/bin/env node
// 检查用的仿公众号文章页（127.0.0.1:<端口>，端口由 跑检查.sh 挑一个空着的传进来）：页面照 仿公众号数据.mjs 搭。
// 插件读页面的几个脚本另外直接装进页面（检查在页面里调它们、核对读出来的）；保存按钮由装好的插件自己放上去，检查真点。只供 跑检查.sh 用。
// 页面带安全规则只许从本机拿图：假数据里的微信图片地址一个也不真去连（检查不往外发请求），插件整理正文时去要图也会被拦下记着。
import { readFileSync } from "node:fs";
import { createServer } from "node:http";
import * as fake from "./仿公众号数据.mjs";

const PORT = Number(process.argv[2]);
if (!PORT) throw new Error("用法：node 仿公众号页面.mjs <端口>");
const SCRIPTS = {
  "/plugin/protocol.js": "通用/协议.js",
  "/plugin/script.js": "平台/公众号/页面脚本.js",
  "/plugin/textpost.js": "平台/公众号/短文.js",
  "/plugin/pictures.js": "平台/公众号/小绿书.js",
  "/plugin/article.js": "平台/公众号/文章数据.js",
  "/plugin/snapshot.js": "平台/公众号/整页.js",
  "/plugin/page.js": "平台/公众号/读文章页.js",
};
// 页面引的样式表（真页面引的是微信的，插件只记地址、不去要它）。标题下面那一行照 2026-12 微信样式表里的规则排（新版排法是 open_redesign_style），
// 连微信给整页设的字距一起（字号 0 的那一行里，空白也吃到这半像素）；保存按钮在这一行里排得齐不齐照它量。
// 短文、小绿书正文后面时间那一行照 2026-12-15 两篇真页面引的样式表抄（share_content_page 下面那几条、读屏用的 weui-hidden_abs）；
// 字体写明是苹方：不写的话 Chrome 照机器的语言挑默认字体，英文的机器上换成 Times，字的中线低半像素，按钮就对不上了（云端检查第 02 张）
const SHEET = `body { letter-spacing: 0.034em; }
.rich_media_wrp { padding: 0 20px; }
.rich_media_meta_list { margin-bottom: 22px; line-height: 20px; font-size: 0; }
.rich_media_meta { display: inline-block; vertical-align: middle; margin: 0 10px 10px 0; font-size: 15px; }
.rich_media_meta.icon_appmsg_tag { margin-right: 4px; }
.rich_media_meta.appmsg_title_tag { margin-right: 8px; }
body.open_redesign_style #meta_content.rich_media_meta_list .rich_media_meta { margin-right: 12px; margin-bottom: 10px; font-size: 15px; line-height: 1.45; }
body.page_share_common { letter-spacing: normal; }
.share_content_page { font-family: "PingFang SC", sans-serif; }
.share_content_page .rich_media_meta_list { margin-bottom: 8px; font-size: 15px; }
.share_content_page .rich_media_meta_list .rich_media_meta { font-size: 15px; margin: 0 8px 4px 0; }
.share_content_page .rich_media_meta_list .rich_media_meta:last-child { margin-right: 0; }
.share_content_page .rich_media_meta_list_combine { display: flex; flex-wrap: wrap; }
.weui-hidden_abs { opacity: 0; position: absolute; width: 1px; height: 1px; overflow: hidden; }`;
const POLICY = "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self'";
const checkScripts = Object.keys(SCRIPTS);
const PAGES = {
  "/s/FakeShortLink01": () => fake.articlePage({ checkScripts }),
  "/s/Redesign": () => fake.articlePage({ bodyClass: "open_redesign_style", checkScripts }),
  "/s/NoBody": () => fake.articlePage({ withBody: false, checkScripts }),
  "/s/Paid": () => fake.articlePage({ script: fake.pageScript({ paid: "" }), checkScripts }),
  "/s/TextPost": () => fake.textPostPage({ checkScripts }),
  "/s/Picture": () => fake.picturePage({ checkScripts }),
  "/s/Deleted": () => fake.noticePage({ checkScripts }),
  "/s/Violation": () => fake.noticePage({ text: "此内容因违规无法查看", checkScripts }),
  "/s/Unavailable": () => fake.noticePage({ text: "该内容暂时无法查看", layout: "block", checkScripts }),
  "/mp/wappoc_appmsgcaptcha": () => fake.noticePage({ text: "环境异常", layout: "verify", checkScripts }),
};

// 自动保存那一段（第 05 张）每回要一篇没存过的：/s/Auto<消息编号> 是同一篇文章换个消息编号，算另一篇
const AUTO = /^\/s\/Auto(\d{1,12})$/;

createServer((request, response) => {
  const { pathname } = new URL(request.url, `http://127.0.0.1:${PORT}`);
  if (SCRIPTS[pathname]) {
    response.writeHead(200, { "content-type": "text/javascript; charset=utf-8" });
    response.end(readFileSync(new URL(`../${SCRIPTS[pathname]}`, import.meta.url)));
  } else if (pathname === "/wx.css") {
    response.writeHead(200, { "content-type": "text/css; charset=utf-8" });
    response.end(SHEET);
  } else if (PAGES[pathname] || AUTO.test(pathname)) {
    response.writeHead(200, { "content-type": "text/html; charset=utf-8", "content-security-policy": POLICY });
    response.end(PAGES[pathname] ? PAGES[pathname]() : fake.articlePage({ script: fake.pageScript({ mid: AUTO.exec(pathname)[1] }), checkScripts }));
  } else {
    response.writeHead(404);
    response.end();
  }
}).listen(PORT, "127.0.0.1");
