// 可替换的地方（提示词第 02 张）：原文里留给人换的那几处。换过的照换上的字复制，别的一字不动；同名的几处一起换。
import type { Prompt } from '../../bridge';

export type Fills = Readonly<Record<string, string>>;

/** 有哪几处要填，同名的算一处 */
export const slotNames = ({ text, slots }: Pick<Prompt, 'text' | 'slots'>): string[] =>
  [...new Set(slots.map(({ at, length }) => text.slice(at, at + length)))];

/** 复制出去的那份 */
export function filledText({ text, slots }: Pick<Prompt, 'text' | 'slots'>, fills: Fills = {}): string {
  let out = '', from = 0;
  for (const { at, length } of [...slots].sort((a, b) => a.at - b.at)) {
    if (at < from) continue;
    const raw = text.slice(at, at + length);
    out += text.slice(from, at) + (fills[raw] ?? raw);
    from = at + length;
  }
  return out + text.slice(from);
}

/** 读给人听时怎么叫它：括号不念 */
export const slotName = (raw: string) => raw.replace(/^[[【{<]+\s*|\s*[\]】}>]+$/g, '') || raw;
