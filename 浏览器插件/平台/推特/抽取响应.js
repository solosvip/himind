(() => {
  "use strict";

  // 运行在网页自己的环境（MAIN world）：只从推特已经收到的 GraphQL 响应里挑出原始 Tweet，
  // 不补请求、不改推特的对象。新版推特（2026-12）的推文交出去之前补回旧结构那几样（换成旧结构.js）。
  // 缓存、合并和界面都在另一边（ISOLATED world），两边不共用变量，只靠 postMessage 传数据。
  // manifest 里同一个文件别同时写进 MAIN 和 ISOLATED 两个条目：实测 ISOLATED 那边会拿不到。
  const classic = globalThis.HimindXClassic;

  function tweetId(tweet) {
    return String(tweet?.rest_id || tweet?.legacy?.id_str || "").trim();
  }

  // 新版推特的推文正文在 details 里，legacy 只剩几样（对话编号、语言……），有时整个没有；
  // 长文页单独送来的全文那一份只有作者和长文（article），也收：缓存那边按编号和别的几份合成一条。
  function isTweet(value) {
    if (!value || typeof value !== "object" || !tweetId(value)) return false;
    if (value.__typename === "Tweet" && (value.details || value.article)) return true;
    if (!value.legacy) return false;
    return value.__typename === "Tweet" || Boolean(
      value.legacy.full_text && value.legacy.conversation_id_str,
    );
  }

  function isPromoted(value) {
    return Boolean(
      value?.promotedMetadata ||
        value?.promoted_metadata ||
        value?.legacy?.promoted_metadata,
    );
  }

  // 推特把受限推文包成 TweetWithVisibilityResults.tweet，把条目包成 tweet_results.result。
  // 新版的 tweet_result_by_rest_id 把编号写在外面一层（{ rest_id, result }），里面的推文自己不带：补进去再认。
  function unwrapTweet(value) {
    if (!value || typeof value !== "object") return null;
    if (isTweet(value)) return value;
    const inner = value.result;
    if (inner && typeof inner === "object" && inner.__typename === "Tweet" && !tweetId(inner) && value.rest_id) {
      return unwrapTweet({ ...inner, rest_id: String(value.rest_id) });
    }
    const candidate =
      value.tweet_results?.result ||
      value.tweetResult?.result ||
      value.result ||
      value.tweet;
    if (candidate && candidate !== value) return unwrapTweet(candidate);
    return null;
  }

  function retweetedTweet(tweet) {
    return unwrapTweet(
      tweet?.legacy?.retweeted_status_result || tweet?.retweeted_status_result || tweet?.legacy?.retweeted_status_results,
    );
  }

  /**
   * 从一份 GraphQL JSON 里找出原始 Tweet 和广告编号。遇到一条 Tweet 就不再往里走：
   * 引用、转推原文都留在外层原始对象里；转推原文另按自己的编号再收一份，
   * 因为转推卡上的时间链接指向原文。
   */
  function extract(response) {
    const tweets = new Map();
    const promotedIds = new Set();
    const visited = new Set();

    function visit(value, promoted) {
      if (!value || typeof value !== "object" || visited.has(value)) return;
      visited.add(value);
      const isAd = promoted || isPromoted(value);
      const found = unwrapTweet(value);
      if (found) {
        const raw = classic.upgrade(found);
        if (isAd || isPromoted(raw)) {
          promotedIds.add(tweetId(raw));
          return;
        }
        tweets.set(tweetId(raw), raw);
        const original = retweetedTweet(raw);
        if (original && !isPromoted(original)) tweets.set(tweetId(original), original);
        return;
      }
      for (const child of Array.isArray(value) ? value : Object.values(value)) visit(child, isAd);
    }

    visit(response, false);
    return { tweets: [...tweets.values()], promotedIds: [...promotedIds] };
  }

  // 推特所有页面（首页、详情、长文、个人主页、搜索、书签……）的数据都走 GraphQL（新版是 api.x.com/graphql/…），
  // 不按页面列白名单，免得换个页面按钮就失灵。
  function isGraphqlUrl(url) {
    return /\/graphql\//.test(String(url || ""));
  }

  globalThis.HimindXExtract = Object.freeze({ extract, isGraphqlUrl, tweetId });
})();
