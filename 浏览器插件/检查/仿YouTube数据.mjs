// 仿 YouTube 页面上的几份数据（YouTube这条线第 04 张）：字段照 2026-12-17 调研时真页面上的样子（播放器那份 getPlayerResponse、
// 第一次打开带的 ytInitialData、往下翻时 /youtubei/v1/next 回来的评论、播放器要回来的 json3 字幕），内容全是编的。

export const videoId = "fakeVid0001";
export const otherId = "fakeVid0002";
/** 自动保存（第 06 张）用的两条：都还没存过，排在后面（Shorts 往下刷，刷到一条存一条） */
export const autoIds = ["fakeVid0003", "fakeVid0004"];
export const channelId = "UCfakechannel0000000001";

/** 播放器那一份（movie_player.getPlayerResponse()）：tracks 是字幕列表，不写是有人工英语、人工中文和自动英语三条 */
export function player(id = videoId, { tracks, status = "OK", reason = "", live = false, embeddable = true } = {}) {
  return {
    videoDetails: {
      videoId: id, title: "Small models for notes", shortDescription: "How I take notes.\n\nhttps://example.com/notes", lengthSeconds: "754",
      channelId, author: "Made Up Channel", viewCount: "12345", isLive: live, isLiveContent: live,
      thumbnail: { thumbnails: [{ url: `https://i.ytimg.com/vi/${id}/default.jpg`, width: 120 }, { url: `https://i.ytimg.com/vi/${id}/maxresdefault.jpg`, width: 1280 }] },
    },
    microformat: {
      playerMicroformatRenderer: {
        publishDate: "2026-12-15T04:00:00-08:00", ownerProfileUrl: "http://www.youtube.com/@made_up_channel", category: "Education",
        embed: { iframeUrl: `https://www.youtube.com/embed/${id}`, width: 480, height: 360 },
      },
    },
    playabilityStatus: { status, reason, playableInEmbed: embeddable },
    streamingData: { adaptiveFormats: [{ width: 640, height: 360 }, { width: 1920, height: 1080 }, { mimeType: "audio/mp4" }] },
    captions: {
      playerCaptionsTracklistRenderer: {
        captionTracks: tracks ?? [
          { languageCode: "zh-CN", kind: "", vssId: ".zh-CN", name: { simpleText: "中文（中国）" } },
          { languageCode: "en", kind: "", vssId: ".en", name: { simpleText: "英语" } },
          { languageCode: "en", kind: "asr", vssId: "a.en", name: { simpleText: "英语 (自动生成)" } },
        ],
      },
    },
  };
}

/** 视频页的 next 那份（第一次打开是 ytInitialData）：章节两段、点赞按钮的说明、频道头像 */
export function next(id = videoId) {
  const chapter = (start, title) => ({
    macroMarkersListItemRenderer: { title: { simpleText: title }, onTap: { watchEndpoint: { videoId: id, startTimeSeconds: start } } },
  });
  return {
    currentVideoEndpoint: { watchEndpoint: { videoId: id } },
    contents: {
      twoColumnWatchNextResults: {
        results: {
          results: {
            contents: [
              { videoPrimaryInfoRenderer: { videoActions: { menuRenderer: { topLevelButtons: [{ segmentedLikeDislikeButtonViewModel: {
                likeButtonViewModel: { likeButtonViewModel: { toggleButtonViewModel: { toggleButtonViewModel: { defaultButtonViewModel: {
                  buttonViewModel: { title: "678", accessibilityText: "与另外 678 人一起顶此视频" } } } } } } } }] } } } },
              { videoSecondaryInfoRenderer: { owner: { videoOwnerRenderer: { thumbnail: { thumbnails: [
                { url: "https://yt3.ggpht.com/fake-small", width: 48 }, { url: "https://yt3.ggpht.com/fake-channel-avatar", width: 88 }] } } } } },
            ],
          },
        },
      },
    },
    engagementPanels: [{
      engagementPanelSectionListRenderer: { panelIdentifier: "engagement-panel-macro-markers-description-chapters", content: {
        macroMarkersListRenderer: { contents: [chapter(65, "Why small"), chapter(0, "Intro")] } } },
    }],
  };
}

/** 一条评论（commentEntityPayload）：编号里带点的是回复（回的那条.这一条） */
export function comment(id, { text = "Which model is it?", author = "@curious_viewer", likes = "1.2K", replies = "3", creator = false } = {}) {
  return {
    properties: { commentId: id, content: { content: text }, publishedTime: "1个月前", replyLevel: id.includes(".") ? 1 : 0 },
    author: { channelId: `UC${id.replace(".", "_")}`, displayName: author, avatarThumbnailUrl: `https://yt3.ggpht.com/fake-${id}`, isCreator: creator },
    toolbar: { likeCountNotliked: likes, replyCount: replies },
  };
}

/** 往下翻时 /youtubei/v1/next 回来的一页评论（评论在 frameworkUpdates 里，夹着别的东西） */
export function commentsPage(list) {
  return {
    onResponseReceivedEndpoints: [{ reloadContinuationItemsCommand: { continuationItems: [] } }],
    frameworkUpdates: { entityBatchUpdate: { mutations: [
      { payload: { engagementToolbarStateEntityPayload: { key: "x" } } },
      ...list.map((one) => ({ payload: { commentEntityPayload: one } })),
    ] } },
  };
}

/** 播放器要回来的字幕（json3）：两行 */
export function json3(first = "Small models are fine.") {
  return {
    wireMagic: "pb3",
    events: [{ tStartMs: 0, dDurationMs: 2000, segs: [{ utf8: first }] }, { tStartMs: 2000, dDurationMs: 1500, segs: [{ utf8: "Really." }] }],
  };
}

export const timedtext = (id, lang, kind = "") =>
  `https://www.youtube.com/api/timedtext?v=${id}&caps=asr&opi=1&exp=xpe&lang=${lang}${kind ? `&kind=${kind}` : ""}&fmt=json3&pot=x`;
