// 照真推特 GraphQL 响应的结构（旧版是 2026-10、新版 newTweet 是 2026-12 在真推特上看的字段骨架）编出来的假数据，内容全是虚构的。
// 单元测试和仿推特页面共用这一份；真推文样本只在本机临时目录看，不进仓库。

export function user(handle, { oldShape = false } = {}) {
  const base = { __typename: "User", rest_id: `u-${handle}`, legacy: { name: `${handle} 的名字` } };
  if (oldShape) base.legacy.screen_name = handle;
  else base.core = { screen_name: handle, name: `${handle} 的名字` };
  return base;
}

/**
 * 一条推文。选项：conversation 会话编号；replyTo 回复的是哪一条；text 正文；handle 作者；note 长推文全文；
 * article "preview"（首页那样只有标题和开头）或 "full"（长文页那样带全文）；
 * quote 引用的推文；retweetOf 转推的原文；photos 图片数。
 */
export function tweet(id, options = {}) {
  const key = String(id);
  const author = user(options.handle || "tester", options);
  const value = {
    __typename: "Tweet",
    rest_id: key,
    core: { user_results: { result: author } },
    legacy: {
      id_str: key,
      user_id_str: author.rest_id,
      conversation_id_str: String(options.conversation || key),
      full_text: options.text || `虚构推文 ${key}`,
      favorite_count: options.likes ?? 1,
      created_at: "Thu Oct 22 08:00:00 +0000 2026",
    },
  };
  if (options.replyTo) value.legacy.in_reply_to_status_id_str = String(options.replyTo);
  if (options.note) value.note_tweet = { note_tweet_results: { result: { text: options.note } } };
  if (options.article) {
    const result = {
      rest_id: `a-${key}`,
      title: "虚构长文标题",
      preview_text: "虚构长文的开头……",
      cover_media: { media_info: { original_img_url: "https://img.invalid/cover.jpg" } },
    };
    if (options.article === "full") {
      result.content_state = {
        blocks: [
          { key: "b1", type: "header-two", text: "第一节", entityRanges: [] },
          { key: "b2", type: "unstyled", text: "虚构长文的第一段。", entityRanges: [] },
          { key: "b3", type: "atomic", text: " ", entityRanges: [{ key: 0, offset: 0, length: 1 }] },
        ],
        entityMap: [{ key: "0", value: { type: "MEDIA", data: { mediaItems: [{ mediaId: "m1" }] } } }],
      };
      result.media_entities = [{ media_id: "m1", media_info: { original_img_url: "https://img.invalid/inline.jpg" } }];
    }
    value.article = { article_results: { result } };
    value.legacy.full_text = "https://t.co/invalid";
  }
  if (options.quote) value.quoted_status_result = { result: options.quote };
  if (options.retweetOf) value.legacy.retweeted_status_result = { result: options.retweetOf };
  if (options.photos) {
    value.legacy.extended_entities = {
      media: Array.from({ length: options.photos }, (_, index) => ({
        type: "photo",
        media_url_https: `https://img.invalid/${key}-${index}.jpg`,
      })),
    };
  }
  return value;
}

/**
 * 新版推特（2026-12 起，x-web）的一条推文：正文、时间在 details，计数在 counts，图片在 media_entities2，
 * legacy 只剩对话编号和语言；回复的是哪条在 reply_to_results，引用在 quoted_tweet_results，转推在 legacy.retweeted_status_results。
 * 字段名照 2026-12 在真推特上看的骨架，内容全是虚构的。选项同 tweet，只是 article 只有 "preview"：新版长文页的全文单独送来，见 articleBody。
 */
export function newTweet(id, options = {}) {
  const key = String(id);
  const handle = options.handle || "tester";
  const author = { ...user(handle), avatar: { image_url: `https://img.invalid/${handle}.jpg` } };
  const body = options.article ? "" : options.text || `虚构推文 ${key}`;
  const shown = Array.from(body).length;
  let text = body;
  const media = [];
  if (options.photos) {
    // 图片的短链接在正文末尾，图片那一项只记它的位置（indices），不再写短链本身。
    const link = `https://t.co/p${key}`;
    const start = Array.from(text).length + (text ? 1 : 0);
    text = text ? `${text} ${link}` : link;
    for (let index = 0; index < options.photos; index += 1) {
      media.push({
        __typename: "ApiMediaEntity",
        id_str: `m${key}${index}`,
        type: "photo",
        media_url_https: `https://img.invalid/${key}-${index}.jpg`,
        expanded_url: `https://x.com/${handle}/status/${key}/photo/${index + 1}`,
        indices: [start, start + link.length],
        original_info: { width: 1200, height: 800 },
      });
    }
  }
  if (options.quote) text = `${text} https://t.co/q${key}`.trim();
  if (options.article) text = "https://t.co/invalid";
  const value = {
    __typename: "Tweet",
    __isTweetResult: "Tweet",
    id: `Tweet:${key}`,
    rest_id: key,
    core: { user_results: { id: `User:${author.rest_id}`, result: author } },
    details: {
      full_text: text,
      created_at_ms: Date.UTC(2026, 9, 22, 8, 0, 0),
      display_text_range: [0, shown],
      hashtag_entities: [],
      cashtag_entities: [],
      smarttags: [],
    },
    counts: { reply_count: 0, retweet_count: 0, favorite_count: options.likes ?? 1, quote_count: 0, bookmark_count: 0 },
    legacy: { conversation_id_str: String(options.conversation || key), lang: "zh", possibly_sensitive: false },
    url_entities: [],
    mention_entities: [],
    media_entities2: media,
    views: { count: "10" },
  };
  if (options.replyTo) {
    value.reply_to_results = { __typename: "TweetResults", id: `Tweet:${options.replyTo}`, rest_id: String(options.replyTo) };
    value.reply_to_user_results = { id: "User:u-replied", rest_id: "u-replied", result: { core: { screen_name: "replied" } } };
  }
  if (options.note) value.note_tweet = { is_expandable: true, note_tweet_results: { result: { text: options.note, entity_set: { urls: [] } } } };
  if (options.quote) {
    value.quoted_tweet_results = { result: options.quote };
    value.legacy.quoted_status_permalink = { expanded: `https://x.com/i/status/${options.quote.rest_id}` };
  }
  if (options.retweetOf) value.legacy.retweeted_status_results = { result: options.retweetOf };
  if (options.article) {
    const result = {
      __typename: "Article",
      rest_id: `a-${key}`,
      title: "虚构长文标题",
      preview_text: "虚构长文的开头……",
      cover_media_results: { result: { media_info: { original_img_url: "https://img.invalid/cover.jpg" } } },
    };
    value.article = { article_results: { result } };
  }
  return value;
}

/**
 * 新版推特打开长文页时单独送来的全文（2026-12 在真长文页上看的骨架，内容虚构）：推文本身不带编号、正文、时间，只有作者和长文；
 * 编号写在外面那一层（restIdResult 包）。全文的名字改成下划线连着的：entity_map、entity_ranges、media_items[].media_id。
 */
export function articleBody(id, options = {}) {
  const handle = options.handle || "tester";
  const author = { __typename: "User", id: `VXNlcjp${handle}`, rest_id: `u-${handle}`, core: { screen_name: handle, name: `${handle} 的名字` } };
  const block = (key, type, text, ranges = []) => ({ key, type, text, data: {}, entity_ranges: ranges, inline_style_ranges: [] });
  const content_state = {
    blocks: [
      block("b1", "header-two", "第一节"),
      block("b2", "unstyled", "虚构长文的第一段，链到别处。", [{ key: 1, offset: 11, length: 2 }]),
      block("b3", "atomic", " ", [{ key: 0, offset: 0, length: 1 }]),
      block("b4", "unordered-list-item", "要点一"),
    ],
    entity_map: [
      { key: "0", value: { type: "MEDIA", data: { media_items: [{ media_category: "DraftTweetImage", media_id: "m1" }] } } },
      { key: "1", value: { type: "LINK", data: { url: "https://example.invalid/elsewhere" } } },
    ],
  };
  const media_entities = [{
    id: "QXBpTWVkaWE6m1",
    media_id: "m1",
    media_info: { __typename: "ApiImage", original_img_url: "https://img.invalid/inline.jpg", original_img_width: 1200, original_img_height: 800 },
  }];
  const result = {
    __typename: "Article",
    id: `QXJ0aWNsZUVudGl0eT${id}`,
    title: "虚构长文标题",
    preview_text: "虚构长文的开头……",
    cover_media_results: { result: { media_info: { original_img_url: "https://img.invalid/cover.jpg" } } },
    content_state,
    media_entities,
    plain_text: "第一节\n虚构长文的第一段，链到别处。\n要点一",
    metadata: { first_published_at_secs: 1792656000 },
  };
  return { __typename: "Tweet", id: `VHdlZXQ6${id}`, core: { user_results: { result: author } }, article: { article_results: { result } } };
}

/** 新版推特按编号取一条（tweet_result_by_rest_id）：编号在外面这一层，里面的推文可能不带（articleBody）。 */
export function restIdResult(id, result) {
  return { data: { tweet_result_by_rest_id: { id: `VHdlZXRSZXN1bHRzOj${id}`, rest_id: String(id), result } } };
}

// 受限推文：推特会包一层 TweetWithVisibilityResults。
export function limited(inner) {
  return { __typename: "TweetWithVisibilityResults", tweet: inner };
}

export function entry(result, { promoted = false } = {}) {
  const itemContent = { __typename: "TimelineTweet", itemType: "TimelineTweet", tweet_results: { result } };
  if (promoted) itemContent.promotedMetadata = { advertiser_results: {}, impressionId: "fake" };
  return { entryId: `tweet-${result.rest_id || result.tweet?.rest_id}`, content: { entryType: "TimelineTimelineItem", itemContent } };
}

// 详情页里一组评论（推特叫 conversationthread）。
export function thread(results) {
  return {
    entryId: `conversationthread-${results[0].rest_id}`,
    content: {
      entryType: "TimelineTimelineModule",
      items: results.map((result) => ({ entryId: `item-${result.rest_id}`, item: { itemContent: { tweet_results: { result } } } })),
    },
  };
}

export function recommendedUser(handle) {
  return { entryId: `user-${handle}`, content: { itemContent: { user_results: { result: user(handle) } } } };
}

function instructions(entries) {
  return [{ type: "TimelineClearCache" }, { type: "TimelineAddEntries", entries }];
}

export function homeTimeline(entries) {
  return { data: { home: { home_timeline_urt: { instructions: instructions(entries) } } } };
}

export function tweetDetail(entries) {
  return { data: { threaded_conversation_with_injections_v2: { instructions: instructions(entries) } } };
}

export function tweetResultByRestId(result) {
  return { data: { tweetResult: { result } } };
}

export function userTweets(entries) {
  return { data: { user: { result: { timeline: { timeline: { instructions: instructions(entries) } } } } } };
}
