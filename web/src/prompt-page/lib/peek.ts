// 文字那一类，一格里露着的那几行原文：空行收掉，最多六行（textCell.css 的 max-height）。
// 多高是量出来的：照这一栏多宽把字排在看不见的地方量一回，量过的记着；换了宽窄重新量。
import type { Prompt } from '../../bridge';
import { hasAll, hitsIn, leadIn } from '../../prompts';
import './textCell.css';

/** 露到第几个字为止：六行再宽也写不下这么多 */
export const ENOUGH = 800;
/** 一个字多宽（type-prompt-note），照汉字算；露着的前几行里 */
const WIDE = 14, SHOWN = 5;

const known = new Map<string, number>();
let lane = 0;

/** 几段原文摆进 width 宽，各露多高 */
export function peekHeights(texts: readonly string[], width: number): number[] {
  if (width !== lane) known.clear();
  lane = width;
  const fresh = [...new Set(texts)].filter((one) => !known.has(one));
  if (fresh.length) {
    const room = document.createElement('div');
    room.className = 'prompt-peek-room';
    room.style.width = `${width}px`;
    for (const one of fresh) {
      const words = room.appendChild(document.createElement('div'));
      words.className = 'prompt-peek';
      words.textContent = squeeze(one);
    }
    document.body.append(room);
    fresh.forEach((one, n) => known.set(one, (room.children[n] as HTMLElement).offsetHeight));
    room.remove();
  }
  return texts.map((one) => known.get(one)!);
}

/** 几个换行收成一个，换行两边的空格不要 */
export const squeeze = (text: string) => text.replace(/\s*\n\s*/g, '\n');

/** 一格里露什么 */
export interface Peek {
  /** 搜的词只写在「它做什么」那句里的：把那句摆在原文前面 */
  said: string | null;
  /** 原文从第几个字露起 */
  from: number;
}

export function peekOf({ title, line, text }: Prompt, terms: readonly string[], width: number): Peek {
  const only = (term: string) => !hasAll(`${title}\n${text}`, [term]) && hasAll(line!, [term]);
  return { said: line && terms.some(only) ? line : null, from: peekFrom(text, terms, width) };
}

/** 平时是开头；搜着的，头一处搜到的不在露着的那几行里，就从它那一句露起 */
function peekFrom(text: string, terms: readonly string[], width: number): number {
  const hit = terms.length ? hitsIn(text, terms)[0] : undefined;
  if (!hit) return 0;
  const lines = squeeze(text.slice(0, hit[1])).split('\n').reduce((sum, one) => sum + Math.max(1, Math.ceil((one.length * WIDE) / width)), 0);
  return lines <= SHOWN ? 0 : leadIn(text, hit[0]);
}
