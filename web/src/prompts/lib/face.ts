// 外文的一条能看两份：原文、中文（提示词第 08 张）。中文那份也做成一条提示词的样子：编号、题目、出处都一样，只有字、可替换处、时间段换成中文的，
// 墙、展开的那块、复制都照看着的这份画，不用各自分别。看着哪份记在 promptView 的 faces 里，平时是中文。
// 填过的字照原文那几处的名字记（PromptView.fills）：来回换着看，填的还在。
import type { Prompt } from '../../bridge';
import type { Fills } from './fill';
import { hasAll, termsOf } from './match';
import type { Face, PromptView, ViewStore } from './view';

const faces = new WeakMap<Prompt, Prompt>(), sources = new WeakMap<Prompt, Prompt>();

/** 中文的那份；还没有的是 null */
export function inChinese(prompt: Prompt): Prompt | null {
  const known = faces.get(prompt);
  if (known || !prompt.chinese) return known ?? null;
  const { text, slots } = prompt.chinese, segments = prompt.chinese.segments.map((one, n) => ({ ...one, line: prompt.segments[n]?.line ?? null }));
  const made = { ...prompt, text, slots, segments };
  faces.set(prompt, made);
  sources.set(made, prompt);
  return made;
}

/** 能换着看：有中文的；是外文、点了当场翻的（废纸篓里的不翻） */
export const hasFaces = ({ foreign, chinese, trashed }: Prompt): boolean => chinese !== null || (foreign && !trashed);

/** 看着的是哪份 */
export const faceOf = (prompt: Prompt): Face => (sources.has(prompt) ? 'chinese' : 'original');

/** 墙上占多宽、折几行照哪份算：两份一段对一段的照原文，来回换着看时墙不动 */
export function laidBy(prompt: Prompt): Prompt {
  const source = sources.get(prompt);
  return source && source.segments.length === prompt.segments.length ? source : prompt;
}

/** 搜的几个词里，这一份写着几个 */
function told({ title, line, text, model }: Prompt, terms: readonly string[]): number {
  const all = [title, line, text, model].filter(Boolean).join('\n');
  return terms.filter((term) => hasAll(all, [term])).length;
}

/** 现在看哪份。搜的词另一份里写着的更多，先给那一份；这回搜着时自己换过的，照他换的 */
export function inFace(prompt: Prompt, { faces, q }: Pick<PromptView, 'faces' | 'q'>): Prompt {
  const chinese = inChinese(prompt), chose = faces.get(prompt.id), terms = termsOf(q);
  if (!chinese) return prompt;
  const [own, other] = chose?.face === 'original' ? [prompt, chinese] : [chinese, prompt];
  return chose?.q !== q && told(other, terms) > told(own, terms) ? other : own;
}

/** 中文里的一个名字是原文里的哪几个：两处译成一样的，一起填 */
function namesIn(prompt: Prompt): ReadonlyMap<string, ReadonlySet<string>> {
  const names = new Map<string, Set<string>>(), source = sources.get(prompt)!;
  for (const { at, length, of } of source.chinese!.slots) {
    const own = source.slots[of], name = prompt.text.slice(at, at + length);
    if (own) names.set(name, (names.get(name) ?? new Set()).add(source.text.slice(own.at, own.at + own.length)));
  }
  return names;
}

const named = new WeakMap<Fills, WeakMap<Prompt, Fills>>();

/** 看着的这一份里填了什么：换成它自己的名字 */
export function fillsIn(prompt: Prompt, fills: Fills | undefined): Fills | undefined {
  if (!fills || !sources.has(prompt)) return fills;
  const known = named.get(fills)?.get(prompt);
  if (known) return known;
  const its = Object.fromEntries([...namesIn(prompt)].flatMap(([name, all]) => {
    const own = [...all].find((one) => fills[one] !== undefined);
    return own === undefined ? [] : [[name, fills[own]!]];
  }));
  named.set(fills, (named.get(fills) ?? new WeakMap<Prompt, Fills>()).set(prompt, its));
  return its;
}

/** 在看着的这一份里把 raw 换成 to；换回原样的不算换过 */
export function fillIn(store: ViewStore, prompt: Prompt, raw: string, to: string): void {
  const names = sources.has(prompt) ? (namesIn(prompt).get(raw) ?? []) : [raw];
  for (const name of names) store.fill(prompt.id, name, to === raw ? '' : to);
}
