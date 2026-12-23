// 编的小红书笔记表：结构照真页面（2026-12-16 核对：window.__INITIAL_STATE__.note.noteDetailMap，按笔记编号存着 { note, comments }，
// currentNoteId 这些包在 Vue 的 ref 里），内容全是编的。插件小测试（小红书单元测试.mjs）和仿小红书页面（仿小红书页面.mjs）共用。
export const noteId = "6a0000000000000000000001";
export const videoId = "6a0000000000000000000002";
export const secondId = "6a0000000000000000000003";
/** 页面笔记表里没有的一篇（被删、要登录、要验证时就是这样）：仿页面照样画出那一层 */
export const missingId = "6a0000000000000000000004";
export const userId = "5f0000000000000000000001";

const ref = (value) => ({ __v_isRef: true, __v_isShallow: false, _rawValue: value, _value: value, dep: {} });

export function image(n, { width = 1080, height = 1440 } = {}) {
  const fileId = `notes_pre_post/1040g00000000000000000${String(n).padStart(2, "0")}`;
  const signed = `https://sns-webpic-qc.xhscdn.com/202612160800/0123456789abcdef0123456789abcdef/${fileId}!nd_dft_wlteh_webp_3`;
  return {
    width, height, fileId, url: "", traceId: "", livePhoto: false, stream: {}, urlDefault: signed, urlPre: signed,
    infoList: [{ imageScene: "WB_PRV", url: signed }, { imageScene: "WB_DFT", url: signed }],
  };
}

export function comment(id, name, text, extra = {}) {
  return {
    id, noteId, content: text, createTime: 1797339600000, ipLocation: "上海", likeCount: "12", liked: false, status: 0,
    showTags: [], pictures: [], atUsers: [], invalid: false, subCommentCount: "0", subCommentHasMore: false, subComments: [],
    userInfo: { userId: `u-${id}`, nickname: name, image: `https://sns-avatar-qc.xhscdn.com/avatar/${id}`, xsecToken: "secret-token" },
    ...extra,
  };
}

/** 视频笔记的一档：照真页面（2026-12-16 核对）每档有宽高、大小（字节）、时长（毫秒）、带签名的 masterUrl 和不带签名的 backupUrls */
export function stream(width, height, size, name) {
  return {
    width, height, size, duration: 15000, videoDuration: 15000, format: "mp4", streamDesc: `WEB_${height}`, videoCodec: "h264",
    masterUrl: `http://sns-video-qc.xhscdn.com/stream/fake/${name}.mp4?sign=0123456789abcdef&t=6a000000`,
    backupUrls: [`http://sns-bak-v1.xhscdn.com/stream/fake/${name}.mp4`, `http://sns-video-qn.xhscdn.com/stream/fake/${name}.mp4?sign=0123&t=6a`],
  };
}

/** 视频笔记的 video：几组（真页面叫 EF4……，有的空着），每组几档；capa 里是整篇的秒数 */
export function video({ streams = { EF4: [stream(720, 1280, 15000000, "h264-720"), stream(1080, 1920, 56000000, "h264-1080")],
  EF5: [stream(720, 1280, 13000000, "hevc-720")], EF6: [] } } = {}) {
  return { capa: { duration: 15 }, media: { videoId: 1, video: { duration: 15 }, stream: streams }, image: { firstFrameFileid: "f1" } };
}

export function note({ id = noteId, type = "normal", title = "虚构的海边日落", images = [image(1), image(2)], clip = undefined } = {}) {
  return {
    noteId: id, type, title, desc: "周末去海边拍日落。\n#海边日落[话题]#", time: 1797336000000, lastUpdateTime: 1797336000000,
    ipLocation: "山东", xsecToken: "note-token", shareInfo: { unShare: false }, atUserList: [],
    user: { userId, nickname: "虚构的博主", avatar: "https://sns-avatar-qc.xhscdn.com/avatar/me", xsecToken: "secret-token" },
    interactInfo: { liked: false, likedCount: "3.4万", collected: false, collectedCount: "890", commentCount: "2", shareCount: "5" },
    tagList: [{ id: "t1", name: "海边日落", type: "topic" }],
    imageList: images,
    ...(clip ? { video: clip } : {}),
  };
}

export const comments = [
  comment("c1", "看海的人", "在哪个海边？", { subComments: [comment("c2", "虚构的博主", "青岛的，傍晚去", { showTags: ["is_author"] })] }),
  comment("c3", "路人", "好看"),
];

/** 页面笔记表里有的几篇：图文两篇、视频一篇 */
export const notes = () => ({
  [noteId]: { note: note(), comments },
  [videoId]: { note: note({ id: videoId, type: "video", title: "虚构的视频笔记", images: [image(9)], clip: video() }), comments: [] },
  [secondId]: { note: note({ id: secondId, title: "虚构的第二篇", images: [image(3)] }), comments: [] },
});

/** 页面的 __INITIAL_STATE__：entries 是 { 编号: { note, comments } } */
export function state(entries = notes(), current = noteId) {
  const map = Object.fromEntries(Object.entries(entries).map(([id, one]) => [id, {
    currentTime: 1797400000000, note: one.note, seoRobots: "", widgets: [],
    comments: { list: one.comments, cursor: "", hasMore: false, loading: false, firstRequestFinish: true },
  }]));
  return { note: { noteDetailMap: map, currentNoteId: ref(current), firstNoteId: ref(current) } };
}
