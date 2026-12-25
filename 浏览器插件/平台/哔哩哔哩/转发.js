(() => {
  "use strict";

  // 哔哩哔哩转发的动态（哔哩哔哩这条线第 11 张）：转发的话和原动态一起交，存成一条。
  // 转发的动态没有 /opus/ 那种页面，数据是网页画它时手里那一份（页面数据.js 的 dynamic.item）：自己写的话在 module_dynamic.desc，原动态在 orig。
  // 自己那一份换成 opus 页一样的一个个模块，后台用同一套读法；原动态另放一格 orig：{ type, id_str, opus, card }——
  //   图文、纯文字、专栏：opus 是向哔哩哔哩要来的全文（专栏在这里只有开头一截），要不到整条都不存，不存半截；
  //   视频、番剧、直播这些：opus 里是作者和配的字，card 是封面、标题、地址，视频多一个编号和时长；
  //   已经删了、看不到了：只有 type（DYNAMIC_TYPE_NONE）。
  // 字段 2026-12-24 在登录着的真页面上核对过八条（原动态是图文六条、视频一条、番剧一条）；原动态删了的没碰到过真的，照哔哩哔哩自己的种类名认。
  const KIND = "DYNAMIC_TYPE_FORWARD";
  const GONE = "DYNAMIC_TYPE_NONE";
  const FULL = Object.freeze(["DYNAMIC_TYPE_DRAW", "DYNAMIC_TYPE_WORD", "DYNAMIC_TYPE_ARTICLE"]);
  const list = (value) => (Array.isArray(value) ? value : []);

  /** 写的话：一小截一小截，@ 人、话题、网址各是一截；转发时附的图（「查看图片」那一截带着）接在后面 */
  function paragraphs(desc) {
    const parts = list(desc?.rich_text_nodes);
    const nodes = parts.map((one) => (one.type === "RICH_TEXT_NODE_TYPE_TEXT" ? { word: { words: one.text } } : { rich: one }));
    const pics = parts.flatMap((one) => list(one.pics)).map((one) => ({ ...one, url: one.url || one.src }));
    return [...(nodes.length ? [{ para_type: 1, text: { nodes } }] : []), ...(pics.length ? [{ para_type: 2, pic: { pics } }] : [])];
  }

  /** 网页画动态用的那种写法，换成 opus 页的一个个模块 */
  function modules(one) {
    const { module_author, module_dynamic, module_stat } = one.modules ?? {};
    return [
      { module_type: "MODULE_TYPE_AUTHOR", module_author },
      { module_type: "MODULE_TYPE_CONTENT", module_content: { paragraphs: paragraphs(module_dynamic?.desc) } },
      { module_type: "MODULE_TYPE_STAT", module_stat },
    ];
  }

  /** 原动态里的那条视频、番剧、直播……：哪种就在哪一格里，都有标题；正在直播的整份写成了一段字 */
  function card(major) {
    const live = major?.live_rcmd?.content;
    if (live) {
      try {
        const { title, cover, link } = JSON.parse(live).live_play_info;
        return { title, cover, jump_url: String(link || "").split("?")[0] };
      } catch {
        return null;
      }
    }
    return Object.values(major ?? {}).find((one) => one && typeof one === "object" && one.title) ?? null;
  }

  async function original(orig, full) {
    const type = String(orig?.type || GONE);
    if (type === GONE) return { type };
    const id_str = String(orig.id_str || "");
    if (FULL.includes(type)) {
      const opus = await full(id_str);
      return opus && { type, id_str, opus };
    }
    const found = card(orig.modules?.module_dynamic?.major);
    return { type, id_str, opus: { id_str, modules: modules(orig) }, ...(found && { card: found }) };
  }

  /** shown 是网页手里那一份，full(编号) 去要一条图文的全文；原动态的全文要不到是 null */
  async function read(shown, full) {
    const orig = await original(shown.orig, full);
    return orig && { id_str: String(shown.id_str), type: 0, basic: shown.basic, modules: modules(shown), orig };
  }

  globalThis.HimindBiliForward = Object.freeze({ KIND, read });
})();
