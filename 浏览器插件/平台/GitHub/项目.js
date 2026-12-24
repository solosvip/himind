(() => {
  "use strict";

  // GitHub 的项目主页存成一个「GitHub」项目（GitHub这条线第 02 张）：小圆钮（平台/网页/小圆钮.js）照这一份认、照这一份交；
  // 议题、某个代码文件、别人的主页不归它，照旧存成网页。
  // 平时只看页头写的项目编号，拿它问本机 himind 存过没有；点了保存才读下面这几样。
  // 页面里夹着一份数据（react-app.embeddedData），简介、话题、星数、说明书都在里面，登录凭证（csrf、上传令牌）和看的人是谁也在里面：
  // 只挑 read 里列的几样交，别的一样不碰（后台也只认这几样，GitHubProject.swift）。
  const SOURCE = "github";
  const HOME = "https://github.com/";
  const DATA = 'script[type="application/json"][data-target="react-app.embeddedData"]';
  const XML_NAME = /^[A-Za-z_][\w.-]*$/;
  // XML 1.0 不许有的控制字符：有一个后台整篇都读不了
  const NOT_XML = /[\u0000-\u0008\u000B\u000C\u000E-\u001F\uFFFE\uFFFF]/g;

  const meta = (page, name) => page.querySelector(`meta[name="${name}"], meta[property="${name}"]`)?.getAttribute("content")?.trim() || "";
  const same = (one, other) => one.toLowerCase() === other.toLowerCase();

  /** 网址是 作者/名字 这一层的，回「作者/名字」；别的是空的 */
  function nameHere() {
    const parts = location.pathname.split("/").filter(Boolean);
    return parts.length === 2 ? parts.join("/") : "";
  }

  /** 眼前这个项目的编号；不是项目主页、页头还没换成眼前这个（站内跳转到一半）的是 null */
  function idHere() {
    const name = nameHere();
    const id = meta(document, "octolytics-dimension-repository_id");
    return name && /^\d+$/.test(id) && same(meta(document, "octolytics-dimension-repository_nwo"), name) ? id : null;
  }

  /** 一份页面里夹着的数据：about 是右边「关于」那一栏，readme 是说明书那个文件（没有说明书的是 null）；不是这个项目的、读不出来是 null */
  function dataIn(page, name) {
    for (const one of page.querySelectorAll(DATA)) {
      try {
        const { sidebarAbout: about, codeViewRepoRoute: code } = JSON.parse(one.textContent).payload;
        if (!same(`${about.ownerLogin}/${about.repoName}`, name)) continue;
        return { about, readme: code.overview.overviewFiles.find((file) => file.preferredFileType === "readme") || null };
      } catch { /* 不是这一份，看下一份 */ }
    }
    return null;
  }

  /** 说明书那一段理成 XHTML（后台照 XML 读） */
  function xhtml(html) {
    const box = new DOMParser().parseFromString(html, "text/html").body.firstElementChild;
    if (!box) return "";
    for (const element of [box, ...box.querySelectorAll("*")]) {
      for (const attribute of [...element.attributes]) {
        if (/^on/i.test(attribute.name) || (!attribute.namespaceURI && !XML_NAME.test(attribute.name))) element.removeAttributeNode(attribute);
      }
    }
    return new XMLSerializer().serializeToString(box).replace(NOT_XML, "");
  }

  /** 右边「语言」里排第一的；还没显示出来的是空的 */
  function language() {
    const words = [...(document.querySelector('a[href*="/search?l="]')?.querySelectorAll("span") || [])].map((one) => one.textContent.trim());
    return words.find((word) => word && !word.endsWith("%")) || "";
  }

  /** 正看着「许可证」那一页、或者页面里的数据不是这个项目的，说明书不在眼前：把项目主页重新取一遍 */
  async function pageWith(name) {
    const here = dataIn(document, name);
    if (here && (!here.readme || here.readme.loaded)) return { page: document, data: here };
    try {
      const reply = await fetch(`${location.origin}/${name}`, { headers: { Accept: "text/html" } });
      const page = new DOMParser().parseFromString(await reply.text(), "text/html");
      const data = dataIn(page, name);
      if (reply.ok && data) return { page, data };
    } catch { /* 没取到，照眼前的来 */ }
    return { page: document, data: here };
  }

  async function read(id) {
    const name = nameHere();
    const { page, data } = await pageWith(name);
    const about = data?.about || {};
    const repo = about.repo || {};
    const [owner, title] = name.split("/");
    // 数据里没有说明书正文的（页面改版了），拿页面上排好的那一段
    const readme = data ? data.readme?.richText : page.querySelector("article.markdown-body")?.outerHTML;
    return {
      id,
      owner: about.ownerLogin || owner,
      owner_id: String(repo.ownerId || meta(page, "octolytics-dimension-user_id")),
      name: about.repoName || title,
      avatar: repo.ownerAvatarUrl || "",
      description: about.description || "",
      website: about.website || "",
      topics: (about.topics || []).map((topic) => topic.name),
      language: language(),
      license: repo.license?.spdxId || "",
      stars: about.stargazerCount ?? null,
      forks: about.forksCount ?? null,
      archived: repo.isArchived === true,
      fork: repo.isFork === true,
      cover: meta(page, "og:image"),
      readme: xhtml(readme || ""),
    };
  }

  /** 这一页的地址：手机发来、在收件箱里等着的，himind 照它划掉 */
  const pageUrl = () => globalThis.HimindWebLink.linkOf(location.href).url;

  async function prepare(id, action) {
    const raw = await read(id);
    // 读的那一下换了项目：存哪个说不清，让用户再点一次
    if (idHere() !== id) return { problem: "页面已切换，请重新点按" };
    return {
      key: id,
      payload: globalThis.HimindProtocol.makeCollect({
        source: SOURCE, kind: "project", action, pageUrl: pageUrl(), rootId: id, rootUrl: `${HOME}${raw.owner}/${raw.name}`, raw,
      }),
      savedText: `已保存项目「${raw.name}」`,
      updatedText: `已重新抓取项目「${raw.name}」`,
    };
  }

  /** 站内跳转时网址先变、页头后变：页头变了叫一声 */
  function watch(changed) {
    new MutationObserver(changed).observe(document.head, { subtree: true, childList: true, attributes: true, attributeFilter: ["content"] });
  }

  globalThis.HimindDotSource = Object.freeze({ source: SOURCE, idHere, prepare, pageUrl, watch });
})();
