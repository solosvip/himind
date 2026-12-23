(() => {
  "use strict";

  // Reddit 原帖、评论的原文（Reddit这条线第 02 张）：翻译插件（沉浸式翻译）在「只显示译文」时把原帖、评论 <p> 里的英文直接换成中文
  // （<p> 上带 data-imt-translation-only），存的时候页面上已经没有原文了（2026-12-17 在真页面上看到的，项目测试文件/Reddit调研/插件读页面要点.md）。
  // 所以页面一开始（document_start）就盯着：每块字（编号是 t3_…-post-rtjson-content、t1_…-post-rtjson-content 的那块）出来、长全的时候
  // 照原样记下一份 XHTML，被翻译插件动过（带 data-imt、immersive-translate 的痕迹）以后不再改记的。帖子数据.js 存的时候先用记下的。
  // 只记这一页上出来过的，页面关掉就没了；不向 Reddit 要东西。
  const BLOCK = /^t[13]_[a-z0-9]+-post-rtjson-content$/;
  const TOUCHED = "[data-imt-p], [data-imt-translation-only], [class*='immersive-translate'], font.notranslate";
  const kept = new Map();
  const pending = new Set();

  const touched = (block) => block.matches(TOUCHED) || !!block.querySelector(TOUCHED);

  /** 还没被翻译插件动过的，照现在的样子记一份（长全以前会多记几回，以最后一回为准）；动过的不再改 */
  function keep(block) {
    if (!block.isConnected || touched(block)) return;
    kept.set(block.id, new XMLSerializer().serializeToString(block));
  }

  /** 变了的地方在哪一块字里面（字长出来、换了字）；inside 为真时连它里面新加的块一起找（整块加进来的） */
  function collect(node, inside) {
    const element = node instanceof Element ? node : node?.parentElement;
    if (!element) return;
    const around = element.closest("[id$='-post-rtjson-content']");
    if (around && BLOCK.test(around.id)) pending.add(around);
    if (!inside || !(node instanceof Element)) return;
    for (const block of node.querySelectorAll("[id$='-post-rtjson-content']")) if (BLOCK.test(block.id)) pending.add(block);
  }

  // 变化攒在一起，在同一回里记：翻译插件换字、打标记是同一下做的，记的时候已经看得到标记，不会把中文当原文记下
  new MutationObserver((records) => {
    for (const record of records) {
      collect(record.target, false);
      for (const node of record.addedNodes) collect(node, true);
    }
    for (const block of pending) keep(block);
    pending.clear();
  }).observe(document, { childList: true, subtree: true, characterData: true });

  /** 帖子数据.js 用：这一块记下的原文，没记下是 null */
  const of = (id) => kept.get(String(id)) ?? null;

  globalThis.HimindRedditOriginals = Object.freeze({ of });
})();
