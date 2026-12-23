// 编的抖音作品和评论：结构照真页面自己要来的（2026-12-17 核对录下的请求：作品详情回 aweme_detail，评论回 comments、回复挂在 reply_comment，
// 精选、推荐往下刷回 aweme_list，有的作品写成 JSON 字符串放在 cards[].aweme），内容全是编的，和后台测试里的 FakeDouyin 一个样子。
// 直接打开的图文作品页（第 06 张）不另去要作品详情，作品写在网页自带的页面流里（驼峰写法，stream 照真页面那样包好）。
// 插件小测试（抖音单元测试.mjs）和仿抖音页面（仿抖音页面.mjs）共用。
export const videoId = "7700000000000000001";
export const secondId = "7700000000000000002";
/** 图文作品：推荐列表里写成 JSON 字符串的那一种（第 06 张起能存） */
export const imagesId = "7700000000000000003";
/** 图文作品：只在 /note/<编号> 那一页的页面流里（页面不另去要作品详情） */
export const noteId = "7700000000000000007";
/** 页面没拿到的一条（被删、要登录、要验证时作品详情回 null） */
export const missingId = "7700000000000000004";
/** 自动保存（第 04 张）用的另一页推荐：两条都还没存过，往下刷一条存一条 */
export const autoIds = ["7700000000000000005", "7700000000000000006"];
export const uid = "100000000001";
export const secUid = "MS4wLjABAAAAfakeAuthor0000000000000000000000001";
export const videoUri = "v0200fg10000fake0000000000000001";
export const play = `https://www.douyin.com/aweme/v1/play/?video_id=${videoUri}`;
export const cover = "https://p3-pc-sign.douyinpic.com/obj/tos-cn-i-dy/fakecover0001?lk3s=138a59ce&x-expires=1798714800&x-signature=fake%3D";
/** 2026-12-15 20:00（上海） */
const published = 1797336000;

const image = (url, width = 720, height = 720) => ({ uri: url.split("?")[0].split("/").pop(), url_list: [url], width, height });
/** 图文作品的一张图：地址带签名（真页面上一个月左右过期） */
export const photo = (n) => "https://p3-pc-sign.douyinpic.com/tos-cn-p-0015c000-ce/"
  + `fakephoto${n}~tplv-dy-aweme-images-v2:3000:3000:q75.webp?x-expires=1&x-signature=f`;

function video(uri) {
  const addr = {
    uri,
    url_list: ["https://v26-web.douyinvod.com/fake/video/tos/cn/?a=6383&sign=1", `https://www.douyin.com/aweme/v1/play/?video_id=${uri}&line=0&sign=1`],
    width: 1080, height: 1920, data_size: 152168605,
  };
  return {
    play_addr: addr, duration: 749310, width: 1080, height: 1920, ratio: "default",
    bit_rate: [{ gear_name: "normal_1080_0", play_addr: addr }],
    dynamic_cover: image(cover),
    origin_cover: image("https://p3-pc-sign.douyinpic.com/tos-cn-p-0015/fakeframe~tplv-dy-360p.jpeg?x-expires=1", 360, 640),
    cover: image("https://p3-pc-sign.douyinpic.com/image-cut-tos-priv/fakecut~tplv-dy-resize-origshort-autoq-75:330.jpeg?x-expires=1"),
  };
}

const TEXTS = {
  [videoId]: { title: "虚构的山里露营", text: "虚构的山里露营 第一次带猫去露营，*它* 比我还兴奋。\n第二行 #露营 #带猫出门" },
  [secondId]: { title: "", text: "虚构的第二条 推荐里刷到的 #日常" },
  [imagesId]: { title: "", text: "虚构的图文 九张图看完一次旅行 #旅行" },
  [noteId]: { title: "虚构的周末书店", text: "虚构的周末书店 三家小店，一家比一家安静 #书店" },
  [autoIds[0]]: { title: "", text: "虚构的第五条 一打开就存 #日常" },
  [autoIds[1]]: { title: "", text: "虚构的第六条 往下刷到也存 #日常" },
};

/** 一条作品；图文作品带几张图和背景音乐，video 是抖音拿图和音乐拼的那一段（不当视频） */
export function aweme(id) {
  const { title, text } = TEXTS[id];
  const photos = id === imagesId || id === noteId;
  const item = {
    aweme_id: id, desc: text, create_time: published, aweme_type: photos ? 68 : 0,
    author: { uid, sec_uid: secUid, nickname: "虚构的博主", unique_id: "fakeblogger",
      avatar_thumb: { url_list: ["https://p3-pc.douyinpic.com/aweme/100x100/aweme-avatar/fake-me.jpeg?from=327834062"] } },
    statistics: { digg_count: 34000, collect_count: 890, comment_count: 2637, share_count: 55 },
    text_extra: [{ hashtag_name: "露营", type: 1 }],
    video: photos
      ? { play_addr: { uri: "v0300fg10000fakeslides0000000001", url_list: [] }, cover: image(cover) }
      : video(id === videoId ? videoUri : `v0200fg10000fake000000000000000${id.at(-1)}`),
    duration: photos ? 0 : 749310,
    images: id === imagesId ? [image(photo(1), 1080, 1440), image(photo(2), 1080, 1440)]
      : id === noteId ? [image(photo(3), 2560, 1440), image(photo(4), 1080, 1440), image(photo(5), 1080, 1440)] : null,
  };
  if (photos) item.music = { title: "虚构的午后", author: "虚构乐队", id_str: "7600000000000000001" };
  if (title) item.item_title = title;
  return item;
}

/** 下划线写法改成页面流里的驼峰写法（author、statistics 在页面流里叫 authorInfo、stats） */
function camel(value) {
  if (Array.isArray(value)) return value.map(camel);
  if (!value || typeof value !== "object") return value;
  const renamed = { author: "authorInfo", statistics: "stats" };
  return Object.fromEntries(Object.entries(value).map(([key, one]) => [renamed[key] || key.replace(/_([a-z0-9])/g, (_, c) => c.toUpperCase()), camel(one)]));
}

/** /note/<编号> 那一页自带的页面流：照真页面，一行行「<编号>:<JSON>」拼成的字分几段 push 进 self.__pace_f；
 * 作品那一行外面包着一层也写着编号（没有作者），作品里有的字段写成 "$undefined"；前后还有别的行、一行不是 JSON 的 */
export function stream(id) {
  const item = { ...camel(aweme(id)), logPb: "$undefined", rawAdData: "$undefined" };
  const text = [`0:["$","html",null,{"lang":"zh-CN"}]`, `5:T2c,不是 JSON 的一行`,
    `7:${JSON.stringify(["$", "$L9", null, { awemeId: id, aweme: item }])}`, `8:{"related":[]}`].join("\n") + "\n";
  const half = Math.floor(text.length / 2);
  return [[0], [1, text.slice(0, half)], [1, text.slice(half)]];
}

function comment(cid, name, text, { owner = videoId, user = "200000000001", replyTo = "0", replies = null } = {}) {
  return {
    cid, aweme_id: owner, text, create_time: published + 3600, digg_count: 768, ip_label: "湖南", label_text: "", reply_id: replyTo,
    reply_comment_total: replies?.length ?? 0, reply_comment: replies,
    user: { uid: user, sec_uid: `MS4wLjABAAAAfake-${cid}`, nickname: name,
      avatar_thumb: { url_list: [`https://p3-pc.douyinpic.com/aweme/100x100/fake-${cid}.jpeg`] } },
  };
}

/** 作品详情：/aweme/v1/web/aweme/detail/?aweme_id=<编号>；没拿到的那一条回 null */
export const detail = (id) => ({ status_code: 0, aweme_detail: id in TEXTS ? aweme(id) : null, log_pb: { impr_id: "fake" } });

/** 评论第一页：/aweme/v1/web/comment/list/?aweme_id=<编号>；第一条评论带着作者回的一条 */
export const comments = (id = videoId) => ({
  status_code: 0, cursor: 2, has_more: 0, total: 3,
  comments: [
    comment("c1", "看山的人", "在哪个营地？", { owner: id, replies: [comment("c2", "虚构的博主", "浙江安吉的", { owner: id, user: uid, replyTo: "c1" })] }),
    comment("c3", "路人", "猫好乖", { owner: id }),
  ],
});

/** 展开第一条评论的回复：/aweme/v1/web/comment/list/reply/?item_id=<编号>&comment_id=c1；带着已经有的那条和新的一条 */
export const replies = (id = videoId) => ({
  status_code: 0, cursor: 2, has_more: 0,
  comments: [comment("c2", "虚构的博主", "浙江安吉的", { owner: id, user: uid, replyTo: "c1" }), comment("c4", "看山的人", "谢谢！", { owner: id, replyTo: "c1" })],
});

/** 推荐往下刷：/aweme/v2/web/module/feed/；第二条在 aweme_list 里，图文那一条写成 JSON 字符串放在 cards 里 */
export const feed = () => ({
  status_code: 0, has_more: 1, aweme_list: [aweme(secondId)],
  cards: [{ type: 1, aweme: JSON.stringify(aweme(imagesId)) }],
});

/** 自动保存用的那一页推荐（/?recommend=2，要的时候带 auto=1）：两条视频都在 aweme_list 里 */
export const autoFeed = () => ({ status_code: 0, has_more: 1, aweme_list: autoIds.map(aweme) });
