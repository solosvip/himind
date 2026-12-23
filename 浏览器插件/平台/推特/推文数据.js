(() => {
  "use strict";

  // 本标签页已经加载到的推文原始数据（由「抓取页面数据」从推特响应里收来），
  // 以及点保存时要交出去的那一包。只在 ISOLATED 运行，不碰网页界面。
  const protocol = globalThis.HimindProtocol;
  const SOURCE = "x";
  const MAX_CACHED = 5000; // 一条约 5KB，最多占几十 MB；更早的先丢，丢了的点保存会提示刷新。
  const tweets = new Map();
  const promoted = new Set();

  function tweetId(tweet) {
    return String(tweet?.rest_id || tweet?.legacy?.id_str || "").trim();
  }

  function conversationId(tweet) {
    return String(tweet?.legacy?.conversation_id_str || tweetId(tweet)).trim();
  }

  function isPlainObject(value) {
    return Boolean(value) && typeof value === "object" && !Array.isArray(value);
  }

  // 同一条推文后来又收到一份：新的字段盖掉旧的，新的里没有的字段留着旧的。
  // 首页只带长文的标题和开头，长文页才带全文；先看全文再回首页，全文不会被首页那份冲掉。
  function merge(older, newer) {
    if (!isPlainObject(older) || !isPlainObject(newer)) return newer;
    const result = { ...older };
    for (const [key, value] of Object.entries(newer)) {
      result[key] = Object.hasOwn(older, key) ? merge(older[key], value) : value;
    }
    return result;
  }

  function trim(collection) {
    while (collection.size > MAX_CACHED) {
      collection.delete(collection.keys().next().value);
    }
  }

  function add(list) {
    for (const tweet of list || []) {
      const id = tweetId(tweet);
      if (!id) continue;
      const older = tweets.get(id);
      tweets.delete(id); // Map 按放入先后排，更新过的挪到最新。
      tweets.set(id, older ? merge(older, tweet) : tweet);
    }
    trim(tweets);
  }

  function addPromoted(ids) {
    for (const id of ids || []) promoted.add(String(id));
    trim(promoted);
  }

  // 同一条推文既当广告又正常出现时，正常那张卡片照样能存。
  function isPromoted(id) {
    return promoted.has(String(id)) && !tweets.has(String(id));
  }

  function article(tweet) {
    return tweet?.article?.article_results?.result || null;
  }

  function authorHandle(tweet) {
    const user = tweet?.core?.user_results?.result;
    return String(user?.core?.screen_name || user?.legacy?.screen_name || "").trim();
  }

  function authorId(tweet) {
    return String(tweet?.legacy?.user_id_str || tweet?.core?.user_results?.result?.rest_id || "");
  }

  function byId(left, right) {
    try {
      return BigInt(tweetId(left)) < BigInt(tweetId(right)) ? -1 : 1;
    } catch {
      return 0;
    }
  }

  // 一个对话（第一条推文、作者接着发的串、评论）在 himind 里是一条收藏，记在第一条推文名下。
  // 点对话里哪一条都一样（用户定的：点评论等于存整串）。还没收到数据的按它自己的编号算。
  function keyOf(id) {
    const tweet = tweets.get(String(id));
    return tweet ? conversationId(tweet) : String(id);
  }

  /** 本页已加载的同一对话，按发布先后排好。 */
  function conversation(id) {
    const selected = tweets.get(String(id));
    if (!selected) return null;
    const key = conversationId(selected);
    const grouped = [...tweets.values()].filter((tweet) => conversationId(tweet) === key).sort(byId);
    return { key, first: tweets.get(key) || null, tweets: grouped };
  }

  // 推文串：第一条，加上作者一条接一条回复自己的那些；其余都算评论（作者在评论区回别人的也算）。
  function threadLength(group) {
    const author = authorId(group.first);
    const chain = new Set([group.key]);
    if (!author) return chain.size;
    for (const tweet of group.tweets) {
      if (authorId(tweet) === author && chain.has(String(tweet.legacy?.in_reply_to_status_id_str))) chain.add(tweetId(tweet));
    }
    return chain.size;
  }

  // 收件请求里 X 自己的原始数据（后台 XConversation 照这个读）：对话编号，和本页已加载的这个对话的原始 GraphQL Tweet——
  // 第一条、作者接着发的串、评论，推文串和评论由后台按作者和回复关系自己分。
  function rawData(group) {
    if (!group.tweets.length) throw new Error("Missing raw tweets");
    return { conversation_id: group.key, tweets: group.tweets };
  }

  /** 交给保存流程的那一包；内容不全时只返回给用户看的提示，不发送。 */
  function prepare(id, action, pageUrl) {
    const group = conversation(id);
    if (!group) return { problem: "尚未获取到此推文的内容，请刷新页面后重试" };
    if (!group.first) {
      return { problem: "此推文是回复，所在推文串的第一条尚未加载，请打开其详情页后再保存" };
    }
    const longform = article(group.first);
    if (longform && !longform.content_state?.blocks?.length) {
      return { problem: "这是一篇长文，当前仅加载了开头，请打开长文页面后再保存" };
    }
    const thread = threadLength(group);
    const comments = group.tweets.length - thread;
    const what = longform ? "长文" : thread > 1 ? `推文串（${thread} 条）` : "推文";
    const handle = authorHandle(group.first);
    const who = handle ? ` @${handle} 的` : "";
    const withComments = comments ? `，含 ${comments} 条评论` : "";
    return {
      key: group.key,
      memberIds: group.tweets.map(tweetId),
      payload: protocol.makeCollect({
        source: SOURCE,
        kind: "tweet",
        action,
        pageUrl,
        rootId: group.key,
        rootUrl: `https://x.com/i/status/${group.key}`,
        raw: rawData(group),
      }),
      savedText: `已保存${who}${what}${withComments}`,
      updatedText: `已重新抓取${comments ? `，现含 ${comments} 条评论` : ""}`,
    };
  }

  globalThis.HimindXTweets = Object.freeze({ SOURCE, add, addPromoted, conversation, isPromoted, keyOf, prepare });
})();
