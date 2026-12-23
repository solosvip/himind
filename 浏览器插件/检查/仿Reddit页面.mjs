#!/usr/bin/env node
// 检查用的仿 Reddit 页面（127.0.0.1:<端口>，端口由 跑检查.sh 挑一个空着的传进来）：结构照真页面，内容是编的。
//   /r/MadeUpModels/comments/1fake01/a_madeup_post/   帖子页（view-context=CommentsPage）：一篇文字帖，下面五条评论（楼主回了一条，
//                                                     一条下面写着「3 more replies」没展开）。
//   /r/MadeUpModels/                                  版块列表（SubredditFeed）：一张图、几张图、视频、链接帖、动图帖（第 08 张）各一篇，没有评论。
//   /sized/<宽>x<高>.svg                              那么大的一张图（动图帖的静态图：插件照它载入后的大小量宽高）。
//   /r/MadeUpModels/comments/1fake06/another_post/    自动保存（第 05 张）用的另一篇帖子页：一篇没存过的文字帖，没有评论。
//   /r/MadeUpModels/new/                              几种特殊帖子（第 07 张）：转帖（post-type=crosspost、is-crosspost，content-href 是原帖的地址）、
//                                                     作者删了的（deleted 属性）、版主移除的（slot=post-removed-banner）、投票帖（post-type=poll）。
//   地址后面加 ?translate=only：像翻译插件「只显示译文」那样，页面画好以后把原帖和第一条评论 <p> 里的英文换成中文、打上 data-imt 标记；
//   ?translate=dual：像「双语」那样在每段后面塞 font.notranslate.immersive-translate-target-wrapper 中文块。
// shreddit-post 是页面自己定义的元素：帖子下面那一排画在它的 shadow 里（open），和真页面一样：赞踩、评论、slot[name=repost-button]、
// slot[name=share-button]（里面自带的分享）、靠右那一块、slot[name=action-row-whitespace]；每颗 32 高、隔 12（2026-12-17 真页面上量的，
// 项目测试文件/Reddit调研/插件读页面要点.md）。shadow 晚一会儿才画（真页面也是元素升级以后才画）。
// rdGo(地址) 不重新载入换一页（和真 Reddit 一样），rdTheme(true) 换深色（整页的底）。
// 页面带安全规则只许从本机拿东西：帖子里 Reddit 的图片、视频地址一个也不真去连，谁去要了都记在 __blocked（检查核对插件没向 Reddit 多要东西）。
// 保存按钮由装好的插件自己放上去，检查真点。只供 跑检查.sh 用。
import { createServer } from "node:http";

const PORT = Number(process.argv[2]);
const POLICY = "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self'";
const BOARD = "r/MadeUpModels";
const POST_PATH = `/${BOARD}/comments/1fake01/a_madeup_post/`;
const AUTO_PATH = `/${BOARD}/comments/1fake06/another_post/`;
const STYLE = `
body { margin: 0; padding: 24px; background: #fff; color: #333d42; font: 14px/20px -apple-system, sans-serif; }
body.dark { background: #0e1113; color: #b7cad4; }
shreddit-post { display: block; width: 732px; margin-bottom: 24px; }
h1[slot=title] { margin: 8px 0; font: 600 24px/28px -apple-system, sans-serif; color: #181c1f; }
.md p { margin: 0 0 16px; }
shreddit-comment { display: block; margin-left: 16px; }
.hidden-pages li + li { display: none; }`;

// 页面自己的脚本：shreddit-post（shadow 里画那一排）、换页、深浅色、翻译插件那两种样子
const PAGE_SCRIPT = `(() => {
  const ROW_STYLE = '.row { display: flex; flex-direction: row; align-items: center; gap: 12px; height: 48px; margin-top: 16px; }'
    + '.pill { display: inline-flex; align-items: center; gap: 4px; box-sizing: border-box; height: 32px; padding: 8px 12px; border: 0; border-radius: 999px;'
    + ' background: #e5ebee; color: #000; font: 600 12px/16px -apple-system, sans-serif; }'
    + '.pill:hover { background: #dbe4e9; } .ms-auto { margin-left: auto; display: flex; }';
  const icon = '<svg width="16" height="16" viewBox="0 0 20 20"><circle cx="10" cy="10" r="8" fill="currentColor"/></svg>';
  class SharePill extends HTMLElement {
    connectedCallback() {
      if (this.shadowRoot) return;
      this.attachShadow({ mode: 'open' }).innerHTML = '<style>' + ROW_STYLE + ' :host { display: block; }</style>'
        + '<button class="pill" aria-label="Share">' + icon + 'Share</button>';
    }
  }
  class Post extends HTMLElement {
    connectedCallback() {
      if (this.shadowRoot) return;
      const root = this.attachShadow({ mode: 'open' });
      // 真页面是元素升级以后才画 shadow：晚 300 毫秒
      setTimeout(() => {
        root.innerHTML = '<style>' + ROW_STYLE + '</style>'
          + '<slot name="credit-bar"></slot><slot name="title"></slot><slot name="post-flair"></slot><slot name="post-media-container"></slot>'
          + '<slot name="text-body"></slot><slot></slot><slot name="post-removed-banner"></slot>'
          + '<div class="shreddit-post-container row" aria-label="Actions available for this post">'
          + '<span class="pill">' + icon + this.getAttribute('score') + icon + '</span>'
          + '<button class="pill" name="comments-action-button">' + icon + this.getAttribute('comment-count') + '</button>'
          + '<slot name="repost-button"></slot>'
          + '<slot name="share-button"><shreddit-post-share-button></shreddit-post-share-button></slot>'
          + '<div class="ms-auto"><slot name="mod-content-actions"></slot></div>'
          + '<slot name="action-row-whitespace"></slot></div>';
      }, 300);
    }
  }
  customElements.define('shreddit-post-share-button', SharePill);
  customElements.define('shreddit-post', Post);
  window.__blocked = [];
  document.addEventListener('securitypolicyviolation', (event) => window.__blocked.push(event.blockedURI));
  window.rdTheme = (dark) => { document.body.classList.toggle('dark', dark); return true; };
  window.rdGo = async (path) => {
    history.pushState({}, '', path);
    const html = await (await fetch(path + (path.includes('?') ? '&' : '?') + 'part=1')).text();
    document.querySelector('main').innerHTML = html;
    window.rdTranslate();
    return true;
  };
  // 翻译插件：页面画好以后换字、打标记在同一下做完
  window.rdTranslate = () => {
    const mode = new URLSearchParams(location.search).get('translate');
    if (!mode) return;
    setTimeout(() => {
      const blocks = [document.querySelector('[id$="-post-rtjson-content"][id^="t3_"]'), document.querySelector('[id$="-post-rtjson-content"][id^="t1_"]')];
      for (const block of blocks.filter(Boolean)) {
        for (const p of block.querySelectorAll('p')) {
          if (mode === 'only') {
            p.textContent = '（译文）' + p.textContent.length + ' 个字母的中文';
            p.setAttribute('data-imt-p', '1');
            p.setAttribute('data-imt-translation-only', '1');
          } else {
            const inner = '<font class="immersive-translate-target-inner">（译文）中文</font>';
            p.insertAdjacentHTML('beforeend', '<font class="notranslate immersive-translate-target-wrapper">' + inner + '</font>');
          }
        }
      }
      window.rdTranslated = true;
    }, 600);
  };
  window.rdTranslate();
  window.rdReady = true;
})();`;

const at = (day, hour) => `2026-12-${day}T${hour}:18:11.608000+0000`;
const avatar = (name) => `https://styles.redditmedia.com/t5_fake/styles/profileIcon_${name}.png`;
const rich = (id, paragraphs) =>
  `<div id="${id}-post-rtjson-content" class="md text-14-scalable" dir="auto">${paragraphs.map((p) => `<p>${p}</p>`).join("")}</div>`;

/** 一篇帖子：attrs 是 shreddit-post 的属性，inner 是它亮处的孩子（标题、flair、原帖、图、视频） */
function post({ id, type, title, author = "made_up_maker", view, href = "", body = "", media = "", score = 1700, comments = 610, extra = {} }) {
  const attrs = {
    id: `t3_${id}`, "post-title": title, author, "author-id": "t2_fake", "created-timestamp": at(15, "12"), score, "upvote-ratio": "0.95",
    "comment-count": comments, "subreddit-prefixed-name": BOARD, "subreddit-id": "t5_fake", "post-type": type, "post-language": "en",
    permalink: `/${BOARD}/comments/${id}/${title.toLowerCase().replace(/[^a-z0-9]+/g, "_").slice(0, 30)}/`, "content-href": href,
    domain: href ? new URL(href, "https://www.reddit.com").host : "self.MadeUpModels", icon: avatar(author), "view-context": view, ...extra,
  };
  const attributes = Object.entries(attrs).map(([key, value]) => `${key}="${String(value).replace(/"/g, "&quot;")}"`).join(" ");
  return `<shreddit-post ${attributes}>
  <div slot="credit-bar"><a href="/${BOARD}/">${BOARD}</a> • <a href="/user/${author}/">u/${author}</a></div>
  <h1 slot="title">${title}</h1>
  <div slot="post-flair"><shreddit-post-flair><a><span>Discussion<font
    class="notranslate immersive-translate-target-wrapper">讨论</font></span></a></shreddit-post-flair></div>
  ${media}
  ${body ? `<shreddit-post-text-body slot="text-body"><div class="text-neutral-content"><div>${rich(`t3_${id}`, body)}</div></div>
  </shreddit-post-text-body>` : ""}
  <rpl-dropdown slot="repost-button"></rpl-dropdown>
</shreddit-post>`;
}

/** 一条评论：子评论套在里面（和真页面一样）；more 是下面没展开的「N more replies」 */
function comment({ id, author, parent = "", depth, text, score = 12, more = 0, op = false, children = "" }) {
  const attrs = {
    thingid: `t1_${id}`, author, avatar: avatar(author), created: at(15, "13"), score, depth, postid: "t3_1fake01",
    permalink: `/${BOARD}/comments/1fake01/comment/${id}/`, ...(parent ? { parentid: `t1_${parent}` } : {}), ...(op ? { "is-op": "" } : {}),
  };
  const attributes = Object.entries(attrs).map(([key, value]) => `${key}="${value}"`).join(" ");
  const tail = more ? `<faceplate-partial slot="children" loading="action">${more} more replies</faceplate-partial>` : "";
  return `<shreddit-comment ${attributes}>
  <div id="t1_${id}-comment-rtjson-content" slot="comment" class="md">${rich(`t1_${id}`, [text])}</div>
  ${children}${tail}
</shreddit-comment>`;
}

const BODY = [
  "Small models are <strong>fine</strong> for notes, see <a href=\"https://example.com/notes\">my notes</a>.",
  "They answer in under a second, which changes how you use them.",
];
const COMMENTS = comment({
  id: "c1", author: "curious_reader", depth: 0, text: "Which one do you use?", score: 1000,
  children: comment({
    id: "c2", author: "made_up_maker", parent: "c1", depth: 1, text: "The <em>tiny</em> one.", score: 152, op: true,
    children: comment({ id: "c3", author: "third_voice", parent: "c2", depth: 2, text: "Same here", score: -3, more: 3 }),
  }),
}) + comment({ id: "c4", author: "another_reader", depth: 0, text: "Nice write-up" });

function postPage() {
  return post({ id: "1fake01", type: "text", title: "A made-up post about small models", view: "CommentsPage", body: BODY })
    + `<shreddit-comment-tree id="comment-tree" post-id="t3_1fake01" total-comments="610">${COMMENTS}</shreddit-comment-tree>`;
}

/** 自动保存（第 05 张）用的另一篇：没存过、没有评论 */
function autoPage() {
  return post({ id: "1fake06", type: "text", title: "Another made-up post", view: "CommentsPage", body: ["Saved as soon as it opens."], comments: 0 })
    + `<shreddit-comment-tree id="comment-tree" post-id="t3_1fake06" total-comments="0"></shreddit-comment-tree>`;
}

function feedPage() {
  const image = post({
    id: "1fake02", type: "image", title: "A made-up chart", view: "SubredditFeed", href: "https://i.redd.it/fakeimg0001.png", comments: 3,
    media: '<div slot="post-media-container"><img id="post-image" src="/pixel.png" width="640" height="480" alt=""></div>',
  });
  const pages = [["fakeimg0002.jpeg", 600, 912], ["fakeimg0003.png", 800, 600]].map(([name, width, height], k) => `<li slot="page-${k + 1}"><figure>
    <img src="/pixel.png" width="${width}" height="${height}" alt=""><img loading="lazy" src="https://i.redd.it/${name}" alt=""></figure></li>`).join("");
  const gallery = post({
    id: "1fake03", type: "gallery", title: "Two made-up screenshots", view: "SubredditFeed", href: "https://www.reddit.com/gallery/1fake03", comments: 5,
    media: `<div slot="post-media-container"><gallery-carousel post-id="t3_1fake03"><ul class="hidden-pages">${pages}</ul></gallery-carousel></div>`,
  });
  const packaged = JSON.stringify({ playbackMp4s: { duration: 10, permutations: [
    { source: { dimensions: { width: 390, height: 220 } } }, { source: { dimensions: { width: 1276, height: 720 } } }] } }).replace(/"/g, "&quot;");
  const video = post({
    id: "1fake04", type: "video", title: "A made-up timelapse", view: "SubredditFeed", href: "https://v.redd.it/fakevid0001", comments: 9,
    media: `<div slot="post-media-container"><shreddit-player poster="https://external-preview.redd.it/fakeposter.png" packaged-media-json="${packaged}"
      src="https://v.redd.it/fakevid0001/HLSPlaylist.m3u8?a=signed"></shreddit-player></div>`,
  });
  const link = post({ id: "1fake05", type: "link", title: "A made-up link", view: "SubredditFeed", href: "https://example.com/article", comments: 1 });
  // 动图帖（第 08 张）：照 2026-12-18 真页面上的，播放器放 preview.redd.it 转好的 mp4，没写宽高
  const still = "https://preview.redd.it/fakegif0001.gif?width=640&amp;crop=smart&amp;format=png8&amp;s=still";
  const gif = post({
    id: "1fake11", type: "gif", title: "A made-up loop", view: "SubredditFeed", href: "https://i.redd.it/fakegif0001.gif", comments: 2,
    media: `<div slot="post-media-container"><shreddit-async-loader><shreddit-player gif post-type="gif" poster="${still}"
      src="https://preview.redd.it/fakegif0001.gif?width=1280&amp;format=mp4&amp;s=signed"><img slot="poster" src="/sized/640x360.svg" alt="">
      </shreddit-player></shreddit-async-loader></div>`,
  });
  return image + gallery + video + link + gif;
}

/** 几种特殊帖子（第 07 张）：属性照 2026-12-18 在真页面上、Reddit 的页面代码里读到的 */
function specialPage() {
  const view = "SubredditFeed";
  const cross = post({
    id: "1fake07", type: "crosspost", title: "A made-up crosspost", view, href: "/r/OtherBoard/comments/1orig01/the_original/", comments: 2,
    extra: { "is-crosspost": "" },
    media: `<div slot="post-media-container"><div class="crosspost-credit-bar"><a href="/r/OtherBoard/">r/OtherBoard</a></div>
      <div class="crosspost-title"><a href="/r/OtherBoard/comments/1orig01/the_original/">The original</a></div></div>`,
  });
  const deleted = post({ id: "1fake08", type: "text", title: "A made-up deleted post", view, author: "made_up_maker", comments: 4, extra: { deleted: "" } });
  const removed = post({
    id: "1fake09", type: "text", title: "A made-up removed post", view, comments: 6,
    media: '<div slot="post-removed-banner">Removed by moderator</div>',
  });
  const poll = post({ id: "1fake10", type: "poll", title: "A made-up poll", view, body: ["Which size do you run?"], comments: 8 });
  return cross + deleted + removed + poll;
}

function page(inner) {
  return `<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="${POLICY}">
<title>${BOARD}</title><style>${STYLE}</style><script src="/page.js"></script></head><body><main>${inner}</main></body></html>`;
}

const PIXEL = Buffer.from("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg==", "base64");

createServer((request, response) => {
  const url = new URL(request.url, "http://127.0.0.1");
  const send = (type, body) => {
    response.writeHead(200, { "content-type": type.startsWith("image/") ? type : `${type}; charset=utf-8` });
    response.end(body);
  };
  if (url.pathname === "/page.js") return send("text/javascript", PAGE_SCRIPT);
  if (url.pathname === "/pixel.png") return send("image/png", PIXEL);
  const sized = url.pathname.match(/^\/sized\/(\d+)x(\d+)\.svg$/);
  if (sized) return send("image/svg+xml", `<svg xmlns="http://www.w3.org/2000/svg" width="${sized[1]}" height="${sized[2]}"></svg>`);
  const pages = { [POST_PATH]: postPage, [AUTO_PATH]: autoPage, [`/${BOARD}/`]: feedPage, [`/${BOARD}/new/`]: specialPage };
  const inner = pages[url.pathname]?.() ?? null;
  if (inner === null) {
    response.writeHead(404, { "content-type": "text/plain; charset=utf-8" });
    return response.end("没有这一页");
  }
  return send("text/html", url.searchParams.has("part") ? inner : page(inner));
}).listen(PORT, "127.0.0.1");
