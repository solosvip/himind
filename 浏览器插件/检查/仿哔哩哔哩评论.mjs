// 仿哔哩哔哩的评论接口（哔哩哔哩这条线第 09 张），给 仿哔哩哔哩页面.mjs、仿哔哩哔哩图文.mjs 用。内容照 app/Tests/Samples/BiliCollect.json 的 comments。
//   /x/v2/reply/wbi/main?type=&oid=   滚到评论区那一份：置顶的在 top_replies，别的在 replies，一条评论下面先带一条回复；next 给了就是往下翻，回空的
//   /x/v2/reply/reply?type=&oid=&root=  点开那一条的回复：从头给，先前带着的那一条也在里面，赞数变了
// 每条都比插件要的多几样（真页面就是这样）：看的人点没点过赞、关注没关注，会员、装扮，字里提到的人和表情。
import { readFileSync } from "node:fs";

const { comments } = JSON.parse(readFileSync(new URL("../../app/Tests/Samples/BiliCollect.json", import.meta.url), "utf8"));

/** 网页要来的那一条：编号另有一份数字的，回复只给 shown 条 */
function onPage(one, oid, shown) {
  const { replies, member, content, reply_control: control, ...rest } = structuredClone(one);
  return {
    ...rest, rpid: Number(rest.rpid), rpid_str: rest.rpid, oid: Number(oid), action: 1, assist: 0, invisible: false,
    member: { ...member, sex: "保密", vip: { vipType: 2 }, following: 1, pendant: {} },
    content: { ...content, members: [], emote: { "[doge]": { url: "" } }, max_line: 6 },
    reply_control: { ...control, following: true, sub_reply_entry_text: "共几条回复", time_desc: "昨天发布" },
    replies: replies.length ? replies.slice(0, shown).map((reply) => onPage(reply, oid, 0)) : null,
  };
}

/** 网页要这个地址时回什么 */
export function commentReply(url) {
  const oid = url.searchParams.get("oid");
  if (url.pathname.endsWith("/reply/reply")) {
    const root = comments.list.find((one) => one.rpid === url.searchParams.get("root"));
    return { code: 0, data: { page: { num: 1, size: 10, count: root.rcount }, root: onPage(root, oid, 0), upper: { mid: Number(comments.upper) },
      replies: root.replies.map((reply) => onPage(reply, oid, 0)) } };
  }
  const [top, ...others] = comments.list;
  const further = url.searchParams.has("next");
  const early = (one) => ({ ...one, replies: one.replies.map((reply) => ({ ...reply, like: 1 })) });
  return { code: 0, data: { cursor: { all_count: comments.total, is_end: further, mode: 3 }, upper: { mid: Number(comments.upper) },
    top_replies: further ? null : [onPage(top, oid, 1)], replies: further ? null : others.map((one) => onPage(early(one), oid, 1)) } };
}

/** 放进仿页面的脚本：thread() 回眼前这一条的评论归在哪一处。都等网页要完才算好 */
export const COMMENT_SCRIPT = `((thread) => {
  const want = async (path) => {
    const { type, oid } = thread();
    await (await fetch('/x/v2/reply/' + path + 'type=' + type + '&oid=' + oid)).json();
    return true;
  };
  window.biliScroll = async () => (await want('wbi/main?')) && want('wbi/main?next=2&');
  window.biliUnfold = (root) => want('reply?root=' + root + '&pn=1&ps=10&');
})`;
