(() => {
  "use strict";

  // 哔哩哔哩网页上已经显示出来的评论（哔哩哔哩这条线第 09 张）：装在页面自己那一层（MAIN）。滚到评论区、往下翻、点开回复时网页自己会去要，
  // 回来时顺手记下（网页请求.js），不替用户往下翻：翻到哪记到哪。视频、动态、专栏是同一个接口（x/v2/reply/wbi/main，回复是 x/v2/reply/reply）。
  // 是哪一条的评论照请求地址里的 type 和 oid 认（视频是 1 和 aid，动态、专栏照页面自带的 basic）：回话里的 oid 是数字，动态的编号有十八位，读成数字会不准。
  // 滚到底网页还会再要两三回空的、换一种排序会从头要一遍：都并进已经记下的，先看到的排前面。
  // 用哔哩哔哩自己的字段名，只留用得上的几样；看的人点没点过赞、关注没关注这些不记。2026-12-24 在登录着的三种真页面上核对过。
  const requests = globalThis.HimindBiliRequests;
  const threads = requests.recent(4); // 「type/oid」 → { total, upper, list }
  const list = (value) => (Array.isArray(value) ? value : []);
  const keyOf = (one) => (/^\d+$/.test(String(one?.type)) && /^\d+$/.test(String(one?.oid)) ? `${one.type}/${one.oid}` : "");

  function trimmed(one) {
    const place = one.reply_control?.location;
    const pictures = list(one.content?.pictures).map(({ img_src, img_width, img_height }) => ({ img_src, img_width, img_height }));
    return {
      rpid: String(one.rpid_str || one.rpid), ctime: one.ctime, like: one.like, rcount: one.rcount,
      member: { mid: String(one.member?.mid || one.mid || ""), uname: one.member?.uname, avatar: one.member?.avatar },
      content: { message: String(one.content?.message || ""), ...(pictures.length && { pictures }) },
      ...((place || one.reply_control?.is_up_top) && {
        reply_control: { ...(place && { location: place }), ...(one.reply_control.is_up_top && { is_up_top: true }) },
      }),
      replies: [],
    };
  }

  /** 并进一串里：记过的换成新的那份（赞数变了），它下面的回复留着；没记过的接在后面，first 是放到最前面 */
  function add(into, raw, first = false) {
    if (!raw?.rpid || raw.invisible === true) return;
    const fresh = trimmed(raw);
    const at = into.findIndex((one) => one.rpid === fresh.rpid);
    if (at >= 0) fresh.replies = into[at].replies;
    if (at >= 0) into[at] = fresh;
    else if (first) into.unshift(fresh);
    else into.push(fresh);
    for (const reply of list(raw.replies)) add(fresh.replies, reply);
  }

  function threadOf(address) {
    const key = keyOf({ type: address.searchParams.get("type"), oid: address.searchParams.get("oid") });
    if (!key) return null;
    const thread = threads.get(key) ?? { total: null, upper: "", list: [] };
    threads.set(key, thread);
    return thread;
  }

  requests.listen(/^\/x\/v2\/reply\/(?:wbi\/)?main$/, (body, address) => {
    const thread = body?.code === 0 && body.data && threadOf(address);
    if (!thread) return;
    if (Number.isSafeInteger(body.data.cursor?.all_count)) thread.total = body.data.cursor.all_count;
    if (body.data.upper?.mid) thread.upper = String(body.data.upper.mid);
    for (const one of list(body.data.replies)) add(thread.list, one);
    for (const one of list(body.data.top_replies)) add(thread.list, one, true);
  });

  requests.listen(/^\/x\/v2\/reply\/(?:wbi\/)?reply$/, (body, address) => {
    const thread = body?.code === 0 && body.data && threadOf(address);
    if (!thread) return;
    const root = thread.list.find((one) => one.rpid === address.searchParams.get("root"));
    if (root) for (const one of list(body.data.replies)) add(root.replies, one);
  });

  /** 这一条已经显示出来的评论 { total, upper, list }；一条都没有是 null */
  function of(asked) {
    const thread = threads.get(keyOf(asked));
    return thread?.list.length ? thread : null;
  }

  globalThis.HimindBiliComments = Object.freeze({ of });
})();
