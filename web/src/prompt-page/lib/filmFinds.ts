// 搜到的词落在一条胶片的哪里：露得出来的那几段（抬起来、标黄），还是别处（开头、要求那几行，写在名字后面）。
import type { Span } from '../../bridge';
import { hitsIn, type Stretch } from '../../prompts';

export interface Finds {
  /** 每一段里搜到的头一处；没有的是 undefined */
  inside: readonly (Stretch | undefined)[];
  /** 只写在别处的词：头一处 */
  note: Stretch | undefined;
}

/** spans：露得出来的几段。一个词段里段外都有的，看段里的就够了 */
export function findsIn(text: string, spans: readonly Span[], terms: readonly string[]): Finds {
  const hits = hitsIn(text, terms), word = ([from, to]: Stretch) => text.slice(from, to).toLowerCase();
  const within = ([from]: Stretch, { at, length }: Span) => from >= at && from < at + length;
  const seen = new Set(hits.filter((one) => spans.some((span) => within(one, span))).map(word));
  return { inside: spans.map((span) => hits.find((one) => within(one, span))), note: hits.find((one) => !seen.has(word(one))) };
}
