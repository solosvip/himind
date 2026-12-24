// 仿的 GitHub（GitHub这条线第 02 张的检查）：项目、作者、说明书全是编的，结构照 2026-12-24 看过的公开项目主页。
//   /作者/名字                 项目主页：页头写着项目编号；页面里夹着一份数据，简介、星数、说明书在里面，登录凭证、看的人是谁也在里面；
//                             右边的「语言」晚一点才显示出来
//   /作者/名字?tab=MIT-1-ov-file  正看着许可证那一页：数据里说明书没有载
//   /作者/名字/issues/3        议题：页头也写着项目编号，可它不是主页
//   /作者                     个人主页
//   /made-up-author/no-number 页头没写编号的项目主页（页面改版了会这样）
// visit(地址)：站内跳转，不刷新页面。和真的一样，网址先变，过一会儿页头、数据、正文才换成新那一页
import http from "node:http";

const PORT = Number(process.argv[2]);
const PIXEL = Buffer.from("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==", "base64");
const SECRET = "FAKE-CSRF-0001";

const PROJECTS = {
  "made-up-author/tiny-lamp": {
    id: "900100200", ownerId: 7001, about: "一盏编出来的小台灯", website: "https://lamp.example.com", topics: ["lamp", "command-line"], stars: 1234, forks: 56,
    language: "Swift", said: "先装上，再开灯",
  },
  "another-made-up/wechat-lamp": {
    id: "900100201", ownerId: 7002, about: "另一盏编的灯", website: null, topics: [], stars: 0, forks: 0, language: "Go", said: "这是另一盏灯的说明书", archived: true,
  },
  "made-up-author/no-number": { id: "", ownerId: 7001, about: "", website: null, topics: [], stars: 3, forks: 0, language: "C", said: "页头没写编号的项目" },
};

// 说明书排好的样子：写着点了做什么的、XML 不认的属性名、看不见的控制字符，都是 himind 照 XML 读的时候会卡住的
const readme = (name, one) => `<article class="markdown-body entry-content container-lg" itemprop="text">
<div class="markdown-heading" dir="auto"><h1>${name}</h1><a class="anchor" href="#${name}"><svg class="octicon"><path d="m7 3"></path></svg></a></div>
<p dir="auto" onclick="alert(1)" @click="go">${one.said}&nbsp;\u0008<br>换一行<img src="/${name}/raw/main/shot.png" alt="截图"></p>
<ul><li>找得到</li><li>看得清</li></ul></article>`;

const escape = (value) => JSON.stringify(value).replaceAll("<", "\\u003c");

function page(path, tab) {
  const name = path.split("/").slice(1, 3).join("/");
  const one = PROJECTS[name];
  const home = Boolean(one) && path === `/${name}`;
  const head = (one ? `
  <meta name="octolytics-dimension-user_id" content="${one.ownerId}">
  ${one.id && `<meta name="octolytics-dimension-repository_id" content="${one.id}">`}
  <meta name="octolytics-dimension-repository_nwo" content="${name}">
  <meta property="og:image" content="http://127.0.0.1:${PORT}/cover/${one.id || 0}.png">` : "") + `
  <meta name="user-login" content="the-one-who-looks"><title>${home ? `${name}: ${one.about}` : `编的一页 ${path}`}</title>`;
  const [ownerLogin, repoName] = name.split("/");
  const terms = "<article class=\"markdown-body\">许可证全文</article>";
  const license = { displayName: "MIT", preferredFileType: "license", tabName: "MIT", loaded: tab, richText: tab ? terms : null };
  const data = home && {
    payload: {
      sidebarAbout: {
        description: one.about, website: one.website, topics: one.topics.map((topic) => ({ name: topic, path: `/topics/${topic}` })),
        stargazerCount: one.stars, forksCount: one.forks, ownerLogin, repoName, viewerHasStarred: true,
        repo: {
          ownerLogin, ownerId: one.ownerId, ownerAvatarUrl: `http://127.0.0.1:${PORT}/u/${one.ownerId}.png?s=60`,
          isFork: false, isArchived: one.archived === true,
          license: { spdxId: "MIT", name: "MIT License" }, currentUserCanPush: false,
        },
      },
      codeViewRepoRoute: {
        overview: {
          overviewFiles: [
            { displayName: "README.md", preferredFileType: "readme", tabName: "README", loaded: !tab, richText: tab ? null : readme(name, one) },
            license,
          ],
        },
      },
      csrf_tokens: { [`/${name}/star`]: { post: SECRET } },
      codeViewTreeRoute: { uploadToken: SECRET, currentUser: { login: "the-one-who-looks" } },
    },
  };
  return `<!doctype html><html lang="en"><head><meta charset="utf-8">${head}</head><body>
<nav><a href="/">编的 GitHub</a></nav>
<main>${home ? `<script type="application/json" data-target="react-app.embeddedData">${escape(data)}</script>
<div id="shown">${tab ? terms : readme(name, one)}</div><aside data-language="${one.language}"><h2>Languages</h2></aside>`
    : `<h1>编的一页</h1><p>${"这一页不是项目主页，这句话是编出来凑长度的。".repeat(6)}</p>`}</main>
<script>
  // 右边的语言是后来才取到的
  const languages = () => setTimeout(() => {
    const aside = document.querySelector('aside[data-language]');
    if (aside) aside.insertAdjacentHTML('beforeend', '<ul><li><a href="' + location.pathname + '/search?l=x"><svg></svg><span>' + aside.dataset.language
      + '</span><span>93.1%</span></a></li><li><a href="' + location.pathname + '/search?l=y"><span>Shell</span><span>6.9%</span></a></li></ul>');
  }, 100);
  languages();
  window.visit = async (path) => {
    history.pushState({}, '', path);
    const next = new DOMParser().parseFromString(await (await fetch(path)).text(), 'text/html');
    await new Promise((done) => setTimeout(done, 400));
    document.querySelectorAll('head meta, head title').forEach((one) => one.remove());
    document.head.append(...next.querySelectorAll('head meta, head title'));
    document.querySelector('main').replaceWith(next.querySelector('main'));
    languages();
  };
</script></body></html>`;
}

http.createServer((request, response) => {
  const { pathname, searchParams } = new URL(request.url, "http://x");
  if (pathname.endsWith(".png")) return response.writeHead(200, { "content-type": "image/png" }).end(PIXEL);
  return response.writeHead(200, { "content-type": "text/html; charset=utf-8" }).end(page(pathname, searchParams.has("tab")));
}).listen(PORT, "127.0.0.1");
