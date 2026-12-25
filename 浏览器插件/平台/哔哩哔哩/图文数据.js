(() => {
  "use strict";

  // 哔哩哔哩图文（动态、专栏，哔哩哔哩这条线第 05 张）：认地址里的编号、拿这一条的数据、拼收件请求。
  // 现在动态和专栏是同一种页面 /opus/<编号>，老专栏的网址 /read/cv… 会自己跳过来；动态还有一个老地址 t.bilibili.com/<编号>。
  // 交给 himind 的 raw 是 { opus: { id_str, basic, modules }, comments }，用哔哩哔哩自己的字段名（后台 BiliOpus、BiliParagraphs 开头写着），只留下用得上的几样：
  // 看的人点没点过赞、作者的装扮这些都不带。basic 里有专栏在老网址 /read/cv… 里的编号：手机发来的老网址照它认出存好了（第 10 张）。
  // comments 是网页上已经显示出来的评论（评论.js），一条都没有就不写，后台留着上一回的。
  // 转发的动态多一格 orig，是原动态（转发.js，第 11 张）。
  // /opus/ 的页面自带这一份（页面数据.js 的 detail）；老地址、动态列表（第 12 张）的页面上没有，向哔哩哔哩要一次（公开的读接口，/opus/ 页自己也用它）。
  const protocol = globalThis.HimindProtocol;
  const video = globalThis.HimindBiliVideo;
  const forward = globalThis.HimindBiliForward;
  const HOST = "https://www.bilibili.com";
  const OLD_HOST = "https://t.bilibili.com";
  const TEXT = Object.freeze({
    missing: "这一条还没读到，稍等一下再点；一直不行就刷新页面",
    // 在列表里存的：页面上常常只有开头一截，不存半截
    cut: "这一条的全文还没读到，稍等一下再点；一直不行就打开这条动态再保存",
  });
  /** 老地址上哪几种动态当图文存；直播、番剧更新这些不是 */
  const KINDS = Object.freeze(["DYNAMIC_TYPE_DRAW", "DYNAMIC_TYPE_WORD", "DYNAMIC_TYPE_ARTICLE", forward.KIND]);
  const VIDEO_KIND = "DYNAMIC_TYPE_AV";

  /** 图文页地址里的编号；old 是老地址（页面上不自带数据，也可能是视频、转发的动态）。别的页面是 null：
   *  UP 主空间 space.bilibili.com/<编号> 里那个是人的编号 */
  function directOf(url) {
    try {
      const { hostname, pathname } = new URL(url);
      const found = hostname !== "space.bilibili.com" && pathname.match(/^\/(opus\/)?(\d{5,20})\/?$/);
      return found ? { id: found[2], old: !found[1] } : null;
    } catch {
      return null;
    }
  }

  const opusUrl = (id) => `${HOST}/opus/${id}`;
  const oldUrl = (id) => `${OLD_HOST}/${id}`;

  /** 问存过没有、收件时带上的这一页的地址：跟踪参数不带 */
  function pageUrl(url) {
    const found = directOf(url);
    if (!found) return "";
    return found.old ? oldUrl(found.id) : opusUrl(found.id);
  }

  /** 这一页存的是哪一条：图文是它自己的编号，老地址上的视频动态是那条视频的 BV 号；认不出、不是这两种的是空的 */
  function idHere(doc, url) {
    const found = directOf(url);
    if (!found) return "";
    if (!found.old) return found.id;
    const shown = video.ask(doc)?.dynamic;
    return shown?.id === found.id ? idOf(shown) : "";
  }

  /** 网页上画出来的一条动态（{ id, type, bvid }）存成什么：视频动态是那条视频的 BV 号，图文是它自己的编号；直播、番剧更新这些不存，是空的 */
  function idOf({ id, type, bvid }) {
    if (type === VIDEO_KIND) return video.directOf(video.watchUrl(bvid)) ? bvid : "";
    return KINDS.includes(type) ? id : "";
  }

  /** 动态列表里照先后每一条存成什么（空的不放按钮），和页面上的 .bili-dyn-item 一一对应 */
  const feed = (doc) => (video.ask(doc, { feed: true })?.feed ?? []).map(idOf);

  /** 这一条的 { id_str, type, modules }：页面自带那一份编号对得上就用；转发的动态用网页画它的那一份；都没有就要一次。拿不到是 null */
  async function read(doc, id, { fetcher = globalThis.fetch.bind(globalThis) } = {}) {
    const page = video.ask(doc, { full: true, item: id });
    if (String(page?.detail?.id_str || "") === id) return page.detail;
    const shown = page?.dynamic?.id === id ? page.dynamic.item : null;
    if (shown?.type === forward.KIND) return forward.read(shown, (one) => full(one, fetcher));
    return full(id, fetcher);
  }

  /** 向哔哩哔哩要一条图文的全文 */
  async function full(id, fetcher) {
    try {
      const got = await video.get(fetcher, `/polymer/web-dynamic/v1/opus/detail?id=${id}&features=htmlNewStyle`);
      return String(got?.item?.id_str || "") === id ? got.item : null;
    } catch {
      return null;
    }
  }

  // MARK: 只留用得上的几样
  const pick = video.pick;
  const list = (value) => (Array.isArray(value) ? value : []);

  function node(one) {
    if (one?.word) return { word: pick(one.word, ["words"]) };
    if (one?.rich) return { rich: pick(one.rich, ["type", "text", "orig_text", "jump_url"]) };
    return one?.formula ? { formula: pick(one.formula, ["latex_content"]) } : {};
  }

  const pictures = (value) => list(value).map((one) => pick(one, ["url", "width", "height"]));

  /** 正文的一段：引用、列表里面还是一段段（页面自带的那一份），读接口回的那一份摊平了，两种都留 */
  function paragraph(one) {
    const out = pick(one, ["para_type"]);
    if (one?.text) out.text = { nodes: list(one.text.nodes).map(node) };
    if (one?.heading) out.heading = { ...pick(one.heading, ["level"]), nodes: list(one.heading.nodes).map(node) };
    if (one?.pic) out.pic = { pics: pictures(one.pic.pics) };
    if (one?.blockquote) out.blockquote = { children: list(one.blockquote.children).map(paragraph) };
    if (one?.code) out.code = pick(one.code, ["lang", "content"]);
    if (one?.list) {
      out.list = pick(one.list, ["style"]);
      const items = Array.isArray(one.list.children) ? "children" : "items";
      out.list[items] = list(one.list[items]).map((item) => ({
        ...pick(item, ["level", "order"]),
        ...(item?.nodes ? { nodes: list(item.nodes).map(node) } : {}),
        ...(item?.children ? { children: list(item.children).map(paragraph) } : {}),
      }));
    }
    if (one?.link_card?.card) {
      const kinds = Object.entries(one.link_card.card).filter(([, card]) => card && typeof card === "object" && card.title);
      out.link_card = { card: Object.fromEntries(kinds.map(([kind, card]) => [kind, pick(card, ["title", "jump_url"])])) };
    }
    return out;
  }

  const KEEP = {
    TITLE: (one) => pick(one, ["text"]),
    TOP: (one) => ({ display: { album: { pics: pictures(one?.display?.album?.pics) } } }),
    AUTHOR: (one) => pick(one, ["mid", "name", "face", "pub_ts"]),
    COLLECTION: (one) => pick(one, ["id", "name"]),
    TOPIC: (one) => pick(one, ["id", "name"]),
    CONTENT: (one) => ({ paragraphs: list(one?.paragraphs).map(paragraph) }),
    EXTEND: (one) => ({ items: list(one?.items).map((item) => pick(item, ["text"])) }),
    STAT: (one) => Object.fromEntries(["like", "coin", "favorite", "forward", "comment"].filter((key) => one?.[key])
      .map((key) => [key, pick(one[key], ["count"])])),
  };

  function trimmed(modules) {
    return list(modules).flatMap((module) => {
      const name = String(module?.module_type || "").replace("MODULE_TYPE_", "");
      const field = `module_${name.toLowerCase()}`;
      return Object.hasOwn(KEEP, name) && module[field] ? [{ module_type: module.module_type, [field]: KEEP[name](module[field]) }] : [];
    });
  }

  const basic = (item) => item.basic && { basic: pick(item.basic, ["comment_type", "comment_id_str"]) };

  /** 转发的动态带着的原动态，一样只留用得上的 */
  function original(orig) {
    const out = pick(orig, ["type", "id_str"]);
    if (orig.opus) out.opus = { id_str: orig.id_str, ...basic(orig.opus), modules: trimmed(orig.opus.modules) };
    if (orig.card) out.card = pick(orig.card, ["title", "cover", "jump_url", "bvid", "duration_text"]);
    return out;
  }

  /** 这一条的评论在哔哩哔哩归在哪一处（评论.js 照它认）：图文动态、纯文字动态、专栏各是一种，都写在这一条自带的 basic 里 */
  const threadOf = (item) => ({ type: item?.basic?.comment_type, oid: String(item?.basic?.comment_id_str || "") });

  /** 交给保存流程的：拿到的这一条拼成收件请求；拿不到的说清怎么办。comments 是已经显示出来的评论 */
  function prepare(item, id, action, url, capturedAt, { comments = null } = {}) {
    const modules = trimmed(item?.modules);
    const author = modules.find((one) => one.module_author)?.module_author;
    if (String(item?.id_str || "") !== id || !author) return { problem: directOf(url) ? TEXT.missing : TEXT.cut };
    const own = item.orig ? oldUrl(id) : opusUrl(id);
    // 1 是专栏，0 是动态
    const word = Number(item.type) === 1 ? "专栏" : "动态";
    return {
      key: id,
      memberIds: [id],
      payload: protocol.makeCollect({
        source: video.SOURCE, kind: "note", action, pageUrl: pageUrl(url) || own, rootId: id,
        rootUrl: own, capturedAt,
        raw: { opus: { id_str: id, ...basic(item), modules }, ...(item.orig && { orig: original(item.orig) }), ...(comments && { comments }) },
      }),
      savedText: author.name ? `已保存「${author.name}」的${word}` : `已保存这条${word}`,
      updatedText: `已重新抓取这条${word}`,
    };
  }

  globalThis.HimindBiliOpus = Object.freeze({ TEXT, directOf, feed, idHere, opusUrl, pageUrl, prepare, read, threadOf });
})();
