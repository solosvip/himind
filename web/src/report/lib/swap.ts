// 报告里一段改好了：原来那几截换成哪几截（纯函数），和换上去那一下的动静——新的淡进来、底下垫一层浅蓝再淡掉，下面的跟着滑到新的地方，不跳一下。
// 一块算一截，一步步里的一步、几点里的一点也各算一截：改一步，别的几步不动。
// 刚开始改的那一段不在眼前（在别的页说的、说的是下面哪一段），滚过去看着它改。
import { useEffect, useLayoutEffect, useRef, type RefObject } from 'react';
import type { Report, ReportBlock } from '../../bridge';
import { animate, reducedMotion, tokenMs, tokenPx, tokenText } from '../../parts';

/** 正文拆成一截截 */
const pieces = (blocks: readonly ReportBlock[]): ReportBlock[] =>
  blocks.flatMap((one): ReportBlock[] => (one.kind === 'list' ? one.items.map((item) => ({ ...one, items: [item] })) : [one]));
const plain = (one: ReportBlock) => JSON.stringify(one, (key, value: unknown) => (key === 'changing' ? undefined : value));
const same = (a: ReportBlock, b: ReportBlock) => plain(a) === plain(b);

/** 助手正在改第几截；没在改是 -1 */
export const changingAt = ({ blocks }: Report) =>
  pieces(blocks).findIndex((one) => one.changing || (one.kind === 'list' && one.items[0]!.changing));

/** 从第几截起不一样，后面有几截还是原来的 */
export function swapped(before: readonly ReportBlock[], after: readonly ReportBlock[]): { from: number; after: number; end: number } | null {
  const was = pieces(before), now = pieces(after), short = Math.min(was.length, now.length);
  let from = 0, rest = 0;
  while (from < short && same(was[from]!, now[from]!)) from++;
  if (from === was.length && from === now.length) return null;
  while (rest < short - from && same(was[was.length - 1 - rest]!, now[now.length - 1 - rest]!)) rest++;
  return { from, after: rest, end: now.length - rest };
}

/** 正文里的一截截，和正文后面跟着的（来源列在最后时） */
const partsOf = (body: HTMLElement) =>
  [[...body.children].flatMap((one) => [...(one.querySelector(':scope > .rp-list')?.children ?? [one])]), body.nextElementSibling]
    .flat().filter((one) => one instanceof HTMLElement);

export function useSwap(report: Report, body: RefObject<HTMLDivElement | null>, lit: RefObject<HTMLElement | null>) {
  const last = useRef<{ report: Report; tops: number[] } | null>(null);
  useLayoutEffect(() => {
    const parts = partsOf(body.current!), tops = parts.map((one) => one.offsetTop), before = last.current;
    last.current = { report, tops };
    const change = before && before.report.edits !== report.edits ? swapped(before.report.blocks, report.blocks) : null;
    if (!before || !change) return;
    const { from, end } = change, fresh = parts.slice(from, end), easing = tokenText('--ease-out');
    for (const el of fresh) animate(el, [{ opacity: 0.4 }, { opacity: 1 }], { duration: tokenMs('--t-control'), easing });
    for (const [at, el] of parts.entries()) {
      const old = before.tops[at + before.tops.length - parts.length];
      if (at < end || old === undefined || old === tops[at] || reducedMotion()) continue;
      const from = { transform: `translateY(${old - tops[at]!}px)` };
      animate(el, [from, { transform: 'none' }], { duration: tokenMs('--t-layout'), easing: tokenText('--ease-layout') });
    }
    const [first, end1] = [fresh[0], fresh.at(-1)], under = lit.current!, pad = tokenPx('--sp-6');
    if (!first || !end1) return;
    under.style.top = `${first.offsetTop - pad}px`;
    under.style.height = `${end1.offsetTop + end1.offsetHeight - first.offsetTop + pad * 2}px`;
    animate(under, [{ opacity: 0 }, { opacity: 1, offset: 0.12 }, { opacity: 1, offset: 0.5 }, { opacity: 0 }], { duration: tokenMs('--t-report-lit') });
  });

  const changing = changingAt(report);
  useEffect(() => {
    const el = changing < 0 ? null : partsOf(body.current!)[changing];
    if (!el) return;
    const { top, bottom } = el.getBoundingClientRect(), foot = tokenPx('--report-foot');
    if (bottom < tokenPx('--tb-band') || top > innerHeight - foot) el.scrollIntoView({ block: 'center', behavior: reducedMotion() ? 'auto' : 'smooth' });
  }, [changing]);
}
