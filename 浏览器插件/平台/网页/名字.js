(() => {
  "use strict";

  // 一个网页叫什么、是哪个网站的（网页这条线第 07 张）。网页自己写的常常不准：标题后面粘着网站名、后面接着一截正文，网站名是建站模板留下的占位词；
  // 有的网站给分享用的标题、简介全站一个样（claude.ai 的 Artifact 都叫「Claude Artifact」），这一页真叫什么只写在标签页上。
  // 只算字，不碰网页：正文.js 把网页上写的几样交进来。
  const SPACE = /\s+/g;
  const SEPARATOR = /^\s*[-–—|·•\\/_:：｜»]+\s*/;
  const BETWEEN = /\s+[-–—|·•:：｜»]+\s+|\s*[|_｜»]+\s*/;
  // 建站模板没改掉的占位词，不是网站的名字
  const PLACEHOLDER = new RegExp("^((site |page |app |website )?(title|name|app|application|website|web ?site|web ?app|home ?page|home|index|untitled)"
    + "|(react|vue|vite|next\\.?js|nuxt) app)$", "i");
  const LONGEST_SITE = 30;
  // 大标题短过这么多字的，后面没隔开就接着写的多半是一句话的开头（「少数派」和「少数派年度征文」），不能当标题
  const WHOLE_HEADING = 8;

  const line = (text) => String(text || "").replace(SPACE, " ").trim();
  const pieces = (text) => line(text).split(BETWEEN).filter(Boolean);
  // 比两个名字是不是一回事时，不看空格、标点、大小写
  const bare = (text) => line(text).toLowerCase().replace(/[\s\p{P}\p{S}]/gu, "");
  const holds = (long, short) => Boolean(short) && long.includes(short);
  /** 大标题和这个标题对得上：标题整个在大标题里，或者大标题占了标题的一半以上（只写着网站名的大标题不算） */
  const agrees = (heading, title) => {
    const [a, b] = [bare(heading), bare(title)];
    return holds(a, b) || (holds(b, a) && a.length * 2 >= b.length);
  };

  /** 给分享用的那个标题是全站通用的：和标签页上的谁也不含谁，网页上又没有和它对得上的大标题 */
  function isShared(given, tab, headings) {
    const [a, b] = [bare(given), bare(tab)];
    return Boolean(a && b) && !PLACEHOLDER.test(tab) && !holds(a, b) && !holds(b, a) && !headings.some((one) => agrees(one, given));
  }

  /** 标题末尾粘着「 - 网站名」的去掉；去完什么都不剩的不去 */
  function withoutSite(title, site) {
    if (!site || !title.endsWith(site)) return title;
    const rest = title.slice(0, -site.length);
    const cut = rest.replace(/\s*[-–—|·•\\/_:：｜»]+\s*$/, "");
    return cut && cut !== rest ? cut : title;
  }

  /**
   * 标签页标题的头一截、末一截，哪一截和网址对得上（「Hugging Face」对 huggingface.co），那一截就是网站名，其余是标题。
   * 末一截写成「Datasets at Hugging Face」的，网站名是 at 后面那几个字。都对不上的回 null
   */
  function byAddress(whole, host) {
    const cuts = pieces(whole);
    const labels = line(host).split(".").slice(0, -1).map(bare).filter(Boolean);
    const isSite = (text) => labels.includes(bare(text));
    if (cuts.length < 2) return null;
    const [first, last] = [cuts[0], cuts.at(-1)];
    const site = isSite(last) ? last : /\s(?:at|on)\s+(.+)$/i.exec(last)?.[1] || "";
    if (isSite(site)) return { title: withoutSite(whole, last), site };
    return isSite(first) ? { title: whole.slice(first.length).replace(SEPARATOR, ""), site: first } : null;
  }

  /** 「作者/仓库名」这样的标题，网址正好也是这么走的：作者是前半截 */
  function ownerOf(title, path) {
    const owner = /^([\w.-]+)\/[\w.-]+$/.exec(title)?.[1] || "";
    return owner && `${path}/`.includes(`/${title}/`) ? owner : "";
  }

  /** 网页大标题是标签页标题的开头：后面隔开的是网站名；没隔开的（中间连空格都没有）是网站把正文接上去了 */
  function opens(title, heading, only) {
    if (!heading || !title.startsWith(heading)) return false;
    const rest = title.slice(heading.length);
    return SEPARATOR.test(rest) || (only && heading.length >= WHOLE_HEADING && /^\p{Script=Han}/u.test(rest));
  }

  /**
   * tab 标签页上的标题；given 网页写给分享用的标题；found 认正文的那一份给的 title、site、author；
   * declared 网页自己写的网站名（先要紧的）；headings 网页里的大标题；host、path 网址里的网站和路径。
   * 回 title、site；标题里认得出作者的多回一个 owner；给分享用的标题是全站通用的，多回一个 generic（那网站的简介也是通用的，别用）
   */
  function names({ tab, given, found, declared, headings, host = "", path = "" }) {
    const whole = line(tab);
    const heads = [...new Set(headings.map(line).filter(Boolean))];
    const generic = isShared(line(given), whole, heads);
    // 通用的那个标题里带着网站名（「Claude Artifact」），标签页末尾那一截是它的话，就是网站名的尾巴
    const cuts = pieces(whole);
    const tail = generic && cuts.length > 1 && holds(bare(given), bare(cuts.at(-1))) ? cuts.at(-1) : "";
    let title = generic ? withoutSite(whole, tail) : line(found?.title) || whole;
    // 认正文的那一份会把两截认反：标题写成网站名。和网址对一对，照对得上的来
    const own = generic ? null : byAddress(whole, host);
    if (own && [own.site, whole].some((one) => bare(one) === bare(title))) title = own.title;
    // 网页把这一篇的标题写成「应用名」（装成应用时叫什么）的，那不是网站名
    const isTitle = (name) => generic && bare(name) === bare(title);
    // 有的网站把口号也写进名字里（「少数派 - 高品质数字消费指南」），取第一截
    let site = declared.map((one) => pieces(one)[0] || "").find((one) => one && !PLACEHOLDER.test(one) && !isTitle(one)) || tail || own?.site || "";
    for (const head of heads) {
      if (own && bare(head) === bare(own.site)) continue;
      // Defuddle 有时已经去掉了尾巴：尾巴照标签页上的标题认；「文章 - 栏目 - 网站」取最后一截
      const glued = [whole, title].find((one) => opens(one, head, heads.length === 1));
      if (!glued) continue;
      const parts = pieces(glued.slice(head.length).replace(SEPARATOR, ""));
      const separated = SEPARATOR.test(glued.slice(head.length)) || parts.length > 1;
      const last = separated ? parts.at(-1) || "" : "";
      if (!site && last.length <= LONGEST_SITE) site = last;
      title = head;
      break;
    }
    const other = line(found?.site);
    site = site || (other !== line(found?.author) && !other.includes(".") && !PLACEHOLDER.test(other) && !isTitle(other) ? other : "");
    title = withoutSite(title, site);
    const owner = ownerOf(title, path);
    return { title, site, ...(owner && { owner }), ...(generic && { generic }) };
  }

  globalThis.HimindWebNames = Object.freeze({ names });
})();
