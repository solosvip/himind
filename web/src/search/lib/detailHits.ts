// 详情里搜到的词全标黄、一打开滚到第一处（待定第 44 张第二块，2026-11-28 用户定「所以，详情里也要标黄啊」）。
// 用浏览器的自定义高亮（CSS.highlights，样式在 detailHits.css）在详情那一块的字上垫黄底，不改详情里的字：推文、长文、公众号、Reddit、网页、
// 笔记、视频文字稿、MD 各画各的，都不用一个个接；选字、复制、链接照旧。评论区、作者简介、「在 himind 里」那一块不搜，也不标（data-no-hits；
// 里面要标的一小块写 data-hits，比如视频文字稿）。详情的字是陆续画出来的（全文、推文串、文字稿后到），跟着变化重画；
// 第一次有一处看得见的词时滚过去（已经在眼前的不动），只滚一回，自己滚了就不再滚。滚之前等这一栏排版连着几帧不变再量：
// 搜索那一下详情这一栏会有一两帧排得乱（内容一下子高出好几倍），那时量的位置不准，会滚到不相干的地方（2026-11-28 截图对比查出来的）。
import { useEffect, type RefObject } from 'react';
import { markParts } from '../../shared';
import './detailHits.css';

/** detailHits.css 里 ::highlight() 用的名字 */
const NAME = 'search-hit';

/** 一段字里搜到的词在哪：[起, 止)（照 markParts：英文不分大小写，长的词先认） */
export function hitSpans(text: string, words: readonly string[]): [number, number][] {
  const spans: [number, number][] = [];
  let at = 0;
  for (const part of markParts(text, words)) {
    if (part.hit) spans.push([at, at + part.text.length]);
    at += part.text.length;
  }
  return spans;
}

/** 这一处要不要标：离它最近的 data-no-hits / data-hits 是哪一个 */
function wanted(node: Node): boolean {
  const near = node.parentElement?.closest('[data-no-hits], [data-hits], script, style');
  return !near || near.hasAttribute('data-hits');
}

/** scroller：详情那一栏的滚动区；words：搜的词（不在搜索结果里是 undefined）；item：换一条重来 */
export function useDetailHits(scroller: RefObject<HTMLElement | null>, words: readonly string[] | undefined, item: unknown) {
  useEffect(() => {
    const root = scroller.current;
    const registry = typeof CSS !== 'undefined' ? CSS.highlights : undefined;
    if (!root || !words?.length || !registry || typeof Highlight === 'undefined') return;
    let scrolled = false;
    let frame = 0;
    let settling = 0;
    /** 最近一次画的那几处 */
    let ranges: Range[] = [];
    // 排版连着 STEADY 帧不变（内容多高、这一栏多宽多高）再滚；一直在变的，等满 SETTLE_MAX 帧也滚
    const settle = (last = '', same = 0, waited = 0) => {
      settling = requestAnimationFrame(() => {
        settling = 0;
        if (scrolled) return;
        const now = `${root.scrollHeight}/${root.clientWidth}/${root.clientHeight}`;
        if ((now !== last || same < STEADY) && waited < SETTLE_MAX) return settle(now, now === last ? same + 1 : 0, waited + 1);
        const first = ranges.find(shown);
        if (!first) return;
        scrolled = true;
        reveal(root, first);
      });
    };
    const paint = () => {
      frame = 0;
      ranges = [];
      const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
      for (let node = walker.nextNode(); node; node = walker.nextNode()) {
        const text = node.nodeValue ?? '';
        if (!text.trim() || !wanted(node)) continue;
        for (const [from, to] of hitSpans(text, words)) {
          const range = new Range();
          range.setStart(node, from);
          range.setEnd(node, to);
          ranges.push(range);
        }
      }
      registry.set(NAME, new Highlight(...ranges));
      if (!scrolled && !settling && ranges.some(shown)) settle();
    };
    const watch = new MutationObserver(() => {
      frame ||= requestAnimationFrame(paint);
    });
    watch.observe(root, { childList: true, subtree: true, characterData: true });
    const mine = () => (scrolled = true);
    root.addEventListener('wheel', mine, { passive: true });
    root.addEventListener('keydown', mine);
    root.addEventListener('pointerdown', mine);
    paint();
    return () => {
      watch.disconnect();
      cancelAnimationFrame(frame);
      cancelAnimationFrame(settling);
      registry.delete(NAME);
      root.removeEventListener('wheel', mine);
      root.removeEventListener('keydown', mine);
      root.removeEventListener('pointerdown', mine);
    };
  }, [scroller, words, item]);
}

/** 排版连着几帧不变才量；最多等几帧 */
const STEADY = 2;
const SETTLE_MAX = 60;

/** 这一处画出来了（藏着的、收起来的量出来是 0 高） */
const shown = (range: Range) => range.getBoundingClientRect().height > 0;

/** 那一处不在眼前（工具栏下面一截到底下一截之间）就把它滚到正中 */
function reveal(scroller: HTMLElement, range: Range) {
  const box = range.getBoundingClientRect();
  const view = scroller.getBoundingClientRect();
  if (box.top >= view.top + view.height * 0.2 && box.bottom <= view.bottom - view.height * 0.1) return;
  scroller.scrollTo({ top: Math.max(0, scroller.scrollTop + box.top - view.top - (view.height - box.height) / 2) });
}
