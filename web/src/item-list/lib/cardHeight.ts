// 图墙里一张没画出来以前估它多高（卡片墙先按估的摆，画出来以后量真实的）。照 wallCard.css 的样子一段段加：
// 图（图文照原图的比例、夹在 3:4 和 4:3 之间，视频 16:9，竖屏的 3:4）、标题（按字估，最多两行；没有图的写在图那一块里，底下没有）、谁和什么时候那一行。
import type { Item } from '../../bridge';
import { tokenPx, tokenText } from '../../parts';
import type { Source } from '../../sources';
import { textWidth } from '../../tweet';
import { lineCount } from '../../projects';
import { cardRatio, cardTitle, onlyWords } from './WallCard';

export interface CardMetrics {
  title: { line: number; char: number; above: number; below: number };
  /** 谁和什么时候那一行多高 */
  meta: number;
  /** GitHub 的项目：名字那一行多高，它和那句话之间、那一行小字上面空多少 */
  project: { name: number; gap: number };
}

export function estimateWallCard(item: Item, colW: number, m: CardMetrics, source: Pick<Source, 'look' | 'tall'>): number {
  const ratio = source.look === 'gallery' ? cardRatio(item) : source.tall ? 3 / 4 : 16 / 9;
  if (onlyWords(item)) return colW / ratio + m.title.above + m.meta;
  const perLine = Math.max(1, colW / Math.max(1, m.title.char));
  const lines = Math.min(2, Math.max(1, Math.ceil(textWidth(cardTitle(item)) / perLine)));
  return colW / ratio + m.title.above + lines * m.title.line + m.title.below + m.meta;
}

/** GitHub 墙上的一个项目（ProjectCard.tsx）：2:1 的封面、名字、那句话、一行小字 */
export function estimateProjectCard(item: Item, colW: number, m: CardMetrics): number {
  const lines = lineCount(item.article?.summary ?? '', colW, m.title.char);
  return colW / 2 + m.title.above + m.project.name + (lines ? m.project.gap + lines * m.title.line : 0) + m.title.below + m.meta;
}

let metrics: CardMetrics | null = null;

export function wallCardMetrics(): CardMetrics {
  if (metrics) return metrics;
  const fontOf = (token: string) => tokenText(token).match(/(\d+(?:\.\d+)?)px\/(\d+(?:\.\d+)?)px/);
  const font = fontOf('--type-body-tight');
  metrics = {
    title: { char: Number(font?.[1] ?? 0), line: Number(font?.[2] ?? 0), above: tokenPx('--sp-8'), below: tokenPx('--sp-4') },
    meta: tokenPx('--avatar-xs'),
    project: { name: Number(fontOf('--type-project')?.[2] ?? 0), gap: tokenPx('--sp-2') },
  };
  return metrics;
}
