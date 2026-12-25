// 编的 Instagram 帖子和评论（Instagram这条线第 05 张）：结构照 2026-12-24 看过的登录以后的网页，内容、账号、编号全是编的。
// 单元测试和仿页面（仿Instagram页面.mjs）共用。夹着看的人赞没赞过、存没存过、关没关注作者这些不该交出去的，检查核对它们没跟着走。
export const seriesCode = "DmadeSer001"; // 三张：图、视频、图；首页第一条，也能单独打开
export const photoCode = "DmadePho002"; // 单张图；首页第二条
export const adCode = "DmadeAds003"; // 首页里的广告
export const reelCode = "DmadeRee004"; // 整屏短视频第一条
export const nextReelCode = "DmadeRee005"; // 往下刷的下一条
export const gridCode = "DmadeGri006"; // 作者主页的格子，网页手里是全的
export const thinCode = "DmadeGri007"; // 作者主页的格子，网页手里只有封面
export const storyCode = "DmadeSto008";
export const goneCode = "DmadeGon009"; // 打开了却什么都没拿到
export const lateCode = "DmadeLat010"; // 单独打开的：帖子写在页面里，评论晚一会儿才到
export const author = { pk: "50000000001", username: "madeup_harbor", full_name: "虚构的港口" };
const HOST = "https://scontent-xyz1-1.cdninstagram.com";

const link = (path) => `${HOST}${path}?stp=dst-jpg_e35&oh=00_made&oe=7FFFFFFF`;
const person = (one = author) => ({ ...one, id: one.pk, profile_pic_url: link(`/face/${one.pk}.jpg`), friendship_status: { following: true } });

export function photo(pk, extra = {}) {
  return {
    pk, id: `${pk}_${author.pk}`, media_type: 1, original_width: 3072, original_height: 4096, accessibility_caption: "编的图片说明",
    image_versions2: { candidates: [{ url: link(`/photo/${pk}.jpg`), width: 1080, height: 1440 }, { url: link(`/small/${pk}.jpg`), width: 480, height: 640 }] },
    ...extra,
  };
}

export const video = (pk, extra = {}) => photo(pk, {
  media_type: 2, original_width: 720, original_height: 1280,
  video_versions: [101, 102, 103].map((type) => ({ type, url: link(`/video/${pk}-${type}.mp4`), width: 720, height: 1280 })),
  video_dash_manifest: '<MPD mediaPresentationDuration="PT12.5S"></MPD>',
  ...extra,
});

/** 一整条：外面那层带编号、作者、正文、数字，和看的人有关的几样 */
export function post(code, medium, extra = {}) {
  return {
    ...medium, code, product_type: medium.media_type === 2 ? "clips" : "feed", taken_at: 1797336000,
    caption: { pk: "18000000000000001", text: "港口的清晨。\n#海边日落", created_at: 1797336000, user: person() },
    user: person(), coauthor_producers: [], location: null, like_count: 3482, comment_count: 126, like_and_view_counts_disabled: false,
    has_liked: true, has_viewer_saved: true, organic_tracking_token: "made-up-token", ...extra,
  };
}

const SERIES = [photo("7000000000000000011"), video("7000000000000000012"), photo("7000000000000000013")];
export const series = post(seriesCode, photo("7000000000000000010"),
  { media_type: 8, product_type: "carousel_container", carousel_media: SERIES, carousel_media_count: 3 });
export const single = post(photoCode, photo("7000000000000000020"));
export const ad = post(adCode, photo("7000000000000000030"), { user: person({ pk: "50000000009", username: "madeup_shop", full_name: "虚构的店" }) });
export const story = post(storyCode, photo("7000000000000000080"), { product_type: "story" });
export const reel = post(reelCode, video("7000000000000000040"), { has_audio: true, play_count: 56000 });
export const nextReel = post(nextReelCode, video("7000000000000000050"), { has_audio: true });
export const late = post(lateCode, photo("7000000000000000090"));
export const grid = post(gridCode, photo("7000000000000000060"));
/** 作者主页的格子有的只给封面、编号和数字，没有正文和发布时间 */
export const thin = { pk: "7000000000000000070", code: thinCode, media_type: 2, image_versions2: grid.image_versions2, like_count: 9, user: { pk: author.pk } };

export function comment(pk, text, { name = "madeup_reader", likes = 3, parent = null, replies = 0 } = {}) {
  return {
    pk, text, created_at: 1797339600, comment_like_count: likes, child_comment_count: replies, parent_comment_id: parent, has_liked_comment: true,
    user: { pk: `6000000${pk}`, id: `6000000${pk}`, username: name, profile_pic_url: link(`/face/${pk}.jpg`) },
  };
}

const edges = (...nodes) => ({ edges: nodes.map((node) => ({ node, cursor: "x" })), page_info: { has_next_page: false } });

/** 首页往下刷要来的一份：两条帖子、一条广告、一条快拍 */
export const feed = {
  data: { xdt_api__v1__feed__timeline__connection: edges(
    { media: series }, { explore_story: { media: single } }, { ad: { ad_id: "1", items: [ad] } }, { media: story },
  ) },
};
/** 点开一条 */
export const one = (media) => ({ data: { xdt_api__v1__media__shortcode__web_info: { items: [media] } } });
export const reels = { data: { xdt_api__v1__clips__home__connection_v2: edges({ media: reel }, { media: nextReel }) } };
export const profile = { data: { xdt_api__v1__feed__user_timeline_graphql_connection: edges(grid, thin) } };
export const comments = {
  data: { xdt_api__v1__media__media_id__comments__connection: edges(
    comment("11", "在哪个港口？", { replies: 2 }), comment("13", "好看", { name: "madeup_passer" }),
  ) },
};
/** 展开一条评论的回复：回复自己没写回的是哪一条，问的时候写着 */
export const replies = {
  data: { xdt_api__v1__media__media_id__comments__parent_comment_id__child_comments__connection: edges(comment("12", "虚构港，早上去", { name: author.username })) },
};
/** 写在页面里的第一屏：外面套着好多层 */
export const embedded = (media, ...said) => ({
  require: [["ScheduledServerJS", "handle", null, [{ __bbox: { require: [["RelayPrefetchedStreamCache", "next", [], ["adp_made", { __bbox: {
    complete: true, result: { ...one(media), extra: said.length ? { comments: edges(...said) } : null },
  } }]]] } }]]],
});
