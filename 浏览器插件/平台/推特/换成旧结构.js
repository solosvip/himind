(() => {
  "use strict";

  // 推特 2026-12 换了新网页（x-web）：推文的正文、时间、计数、图片挪出了 legacy（details、counts、media_entities2……），
  // 回复关系、引用、转推也换了名字。交出去之前在这里补回旧结构的那几样（legacy.full_text、created_at、extended_entities……），
  // 新字段原样留着：后台（app/Sources/Agent/Collect/XTweet.swift）和 推文数据.js 照旧结构读，已经存下的旧数据也不用改。
  // 只在 MAIN world 用（抽取响应.js 调它）；不改推特自己的对象，补出来的是新的一份。旧结构的推文原样返回。

  const DAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
  const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  const SHORT_LINK = /https:\/\/t\.co\/\w+/g;

  function isObject(value) {
    return Boolean(value) && typeof value === "object" && !Array.isArray(value);
  }

  function list(value) {
    return Array.isArray(value) ? value : [];
  }

  // 去掉值是 undefined 的键：新数据里没有的那几样就不写。
  function compact(object) {
    for (const key of Object.keys(object)) if (object[key] === undefined) delete object[key];
    return object;
  }

  /** 旧结构的时间写法「Thu Oct 22 08:00:00 +0000 2026」（后台照这个读）；新数据给的是毫秒数 */
  function classicDate(ms) {
    const time = new Date(Number(ms));
    if (!ms || Number.isNaN(time.getTime())) return undefined;
    const two = (n) => String(n).padStart(2, "0");
    const clock = `${two(time.getUTCHours())}:${two(time.getUTCMinutes())}:${two(time.getUTCSeconds())}`;
    return `${DAYS[time.getUTCDay()]} ${MONTHS[time.getUTCMonth()]} ${two(time.getUTCDate())} ${clock} +0000 ${time.getUTCFullYear()}`;
  }

  // 新数据里图片的短链只留在正文末尾，没写进图片那一项：照它的位置（indices，按字数算）从正文里取回来。
  function linkAt(text, indices) {
    if (!Array.isArray(indices) || indices.length !== 2) return "";
    const piece = Array.from(text).slice(indices[0], indices[1]).join("");
    return /^https:\/\/t\.co\/\w+$/.test(piece) ? piece : "";
  }

  // 长文全文新写法的名字是下划线连着的（entity_map、entity_ranges、media_items[].media_id），旧写法是驼峰（entityMap……）：
  // 整段换成驼峰写法，后台（XArticle.swift）照旧读。全文可能很长，只留换好的一份。
  function camel(value) {
    if (Array.isArray(value)) return value.map(camel);
    if (!isObject(value)) return value;
    const out = {};
    for (const [key, item] of Object.entries(value)) out[key.replace(/_([a-z])/g, (_, letter) => letter.toUpperCase())] = camel(item);
    return out;
  }

  function isNewContent(content) {
    return isObject(content) && ("entity_map" in content || list(content.blocks).some((block) => isObject(block) && "entity_ranges" in block));
  }

  /** 长文：封面挪回 cover_media，全文换回驼峰写法；都不用换的原样返回 */
  function upgradeArticle(article) {
    const result = article?.article_results?.result;
    if (!isObject(result)) return article;
    const cover = !result.cover_media && isObject(result.cover_media_results?.result) ? result.cover_media_results.result : undefined;
    const content = isNewContent(result.content_state) ? camel(result.content_state) : undefined;
    if (!cover && !content) return article;
    const upgraded = compact({ ...result, cover_media: cover || result.cover_media, content_state: content || result.content_state });
    return { ...article, article_results: { ...article.article_results, result: upgraded } };
  }

  /** 引用、转推里那一条：可能是推特包了一层的受限推文 */
  function upgradeResult(value) {
    if (!isObject(value)) return value;
    if (value.__typename === "TweetWithVisibilityResults" && isObject(value.tweet)) return { ...value, tweet: upgrade(value.tweet) };
    return upgrade(value);
  }

  function upgrade(tweet) {
    if (!isObject(tweet)) return tweet;
    // 长文页单独送来的全文那一份只有作者和长文，没有正文那些：只换长文。
    if (!isObject(tweet.details) || typeof tweet.legacy?.full_text === "string") {
      const article = tweet.article ? upgradeArticle(tweet.article) : tweet.article;
      return article === tweet.article ? tweet : { ...tweet, article };
    }
    const details = tweet.details;
    const text = String(details.full_text ?? "");
    const counts = isObject(tweet.counts) ? tweet.counts : {};
    const old = isObject(tweet.legacy) ? tweet.legacy : {};
    const urls = list(tweet.url_entities);
    // 正文里没在链接表里登记的短链：图片的、引用的（推特把它们接在正文末尾）。
    const unlisted = (text.match(SHORT_LINK) || []).filter((link) => !urls.some((url) => url.url === link));
    const media = list(tweet.media_entities2).map((item) =>
      isObject(item) && !item.url ? compact({ ...item, url: linkAt(text, item.indices) || unlisted[0] }) : item,
    );
    const mediaLinks = new Set(media.map((item) => item?.url));
    const quoted = tweet.quoted_tweet_results?.result;
    const quoteLink = unlisted.filter((link) => !mediaLinks.has(link)).pop();
    const retweeted = old.retweeted_status_results?.result;
    const replyUser = tweet.reply_to_user_results;
    const { retweeted_status_results: _movedRetweet, ...keep } = old;
    const legacy = compact({
      ...keep,
      id_str: tweet.rest_id,
      full_text: text,
      created_at: classicDate(details.created_at_ms),
      display_text_range: details.display_text_range,
      user_id_str: tweet.core?.user_results?.result?.rest_id,
      in_reply_to_status_id_str: tweet.reply_to_results?.rest_id,
      in_reply_to_user_id_str: replyUser?.rest_id,
      in_reply_to_screen_name: replyUser?.result?.core?.screen_name,
      reply_count: counts.reply_count,
      retweet_count: counts.retweet_count,
      favorite_count: counts.favorite_count,
      quote_count: counts.quote_count,
      bookmark_count: counts.bookmark_count,
      entities: compact({
        hashtags: details.hashtag_entities,
        symbols: details.cashtag_entities,
        urls,
        user_mentions: tweet.mention_entities,
        media: media.length ? media : undefined,
      }),
      extended_entities: media.length ? { media } : undefined,
      is_quote_status: quoted ? true : undefined,
      quoted_status_id_str: quoted ? quoted.rest_id || quoted.tweet?.rest_id : undefined,
      quoted_status_permalink: quoted && (old.quoted_status_permalink || quoteLink) ? compact({ ...old.quoted_status_permalink, url: quoteLink }) : undefined,
      // 转推的原文挪回旧名字下（内容一样，不留两份）。
      retweeted_status_result: retweeted ? { result: upgradeResult(retweeted) } : undefined,
    });
    // 引用的那条同样挪回旧名字下。
    const { quoted_tweet_results: _movedQuote, ...rest } = tweet;
    return compact({
      ...rest,
      legacy,
      quoted_status_result: quoted ? { result: upgradeResult(quoted) } : undefined,
      article: tweet.article ? upgradeArticle(tweet.article) : undefined,
    });
  }

  globalThis.HimindXClassic = Object.freeze({ upgrade, classicDate });
})();
