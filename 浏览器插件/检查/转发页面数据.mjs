// 哔哩哔哩网页画一条转发的动态时手里那一份（.bili-dyn-item 的 __vue__.data），给仿页面（仿哔哩哔哩图文.mjs）和单元测试用。
// 照样例（app/Tests/Samples/BiliCollect.json 的 forward、forwardVideo）倒推回去，再加上页面上多出来、插件要挑掉的：看的人点没点过赞、关注没关注、装扮、按钮。
// 几层怎么套、叫什么照 2026-12-24 在登录着的真页面上看的；原动态删了的（gone）没碰到过真的，照哔哩哔哩自己的种类名编。
const TEXT = "RICH_TEXT_NODE_TYPE_TEXT";

const words = (nodes) => ({ text: nodes.map((one) => one.text).join(""), rich_text_nodes: nodes, has_more: false });

/** 一条动态：opus 是样例里那种一个个模块的写法 */
function drawn({ id_str, basic, modules }, type, major) {
  const find = (name) => modules.find((one) => one.module_type === `MODULE_TYPE_${name}`)?.[`module_${name.toLowerCase()}`];
  const nodes = (find("CONTENT")?.paragraphs ?? []).flatMap((one) => one.text?.nodes ?? [])
    .map(({ word, rich }) => (word ? { type: TEXT, text: word.words, orig_text: word.words } : { ...rich, rid: "7", style: { bold: false } }));
  const count = Object.entries(find("STAT") ?? {}).map(([name, one]) => [name, { ...one, forbidden: false, ...(name === "like" && { status: true }) }]);
  return {
    id_str, type, visible: true, basic: { ...basic, rid_str: "1", like_icon: { id: 0 } },
    modules: {
      module_author: { ...find("AUTHOR"), type: "AUTHOR_TYPE_NORMAL", following: true, decorate: { id: 1 }, jump_url: "//space.bilibili.com/1/dynamic" },
      module_dynamic: { additional: null, topic: null, desc: nodes.length ? words(nodes) : null, major },
      module_more: { three_point_items: [] },
      module_stat: Object.fromEntries(count),
    },
  };
}

/** 原动态里那条视频，页面上比样例多的 */
const archive = (card) => ({
  type: "MAJOR_TYPE_ARCHIVE",
  archive: { ...card, aid: "1", type: 1, desc: "编的简介", stat: { play: "1.2万" }, badge: { text: "投稿视频" } },
});
/** 图文在这里只有一截，全文要另外去要 */
const cut = {
  type: "MAJOR_TYPE_OPUS",
  opus: { title: null, summary: { text: "#周末去", rich_text_nodes: [{ type: TEXT, text: "#周末去" }], has_more: true }, pics: [] },
};
const gone = { id_str: null, type: "DYNAMIC_TYPE_NONE", visible: true, basic: {}, modules: {
  module_author: { mid: 1, name: "" }, module_dynamic: { major: { type: "MAJOR_TYPE_NONE", none: { tips: "源动态已被作者删除" } } } } };

/** raw 是样例里的那一份（opus、orig） */
export const forwarded = ({ opus, orig }) => ({
  ...drawn(opus, "DYNAMIC_TYPE_FORWARD", null),
  orig: orig.type === "DYNAMIC_TYPE_NONE" ? gone : drawn(orig.opus, orig.type, orig.card ? archive(orig.card) : cut),
});
