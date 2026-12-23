// 正文里最要紧的那句到哪为止（界面整理第 03 张）：列表里露的是哪句，详情里同一句半粗，点进来接得上。
// 列表那句是挑过、接过的（去了记号、网址，短行接在一起），原文一个字不改，所以照着它在原文里一个字一个字对过去。
import { gist, LONGEST_LEAD, textWidth } from '../../tweet';
import type { ProseLine } from './proseLines';

const LINK = /https?:\/\/[^\s，。；！？、）)】」]+/g;
/** 列表接短行时补上去的：空格、全角空格、逗号。原文里没有也算对上 */
const JOINT = /[\s\u3000，]/;

/** 半粗哪句：和列表里露的同一句；太长的（一整段没有标点）不加粗，不然一大块都是粗的 */
export function leadOf(text: string): string {
  const { lead } = gist(text);
  return textWidth(lead) > LONGEST_LEAD ? '' : lead;
}

/** 每一行开头有几个字要半粗；原文里对不上（不该发生）就都不加粗 */
export function leadLengths(paras: readonly (readonly ProseLine[])[], lead: string): number[][] {
  const none = paras.map((lines) => lines.map(() => 0));
  const wanted = [...lead];
  if (wanted.length === 0) return none;
  const lengths = none.map((lines) => [...lines]);
  let at = 0;
  for (const [p, lines] of paras.entries()) {
    for (const [n, line] of lines.entries()) {
      // 网址换成一样长的空格：列表里那句不带它，位置不能变
      const text = line.text.replace(LINK, (url) => ' '.repeat(url.length));
      let end = 0;
      let index = 0;
      for (const char of text) {
        index += char.length;
        while (at < wanted.length && wanted[at] !== char && JOINT.test(wanted[at]!)) at += 1;
        if (at === wanted.length) break;
        if (wanted[at] === char) {
          at += 1;
          end = index;
        }
      }
      lengths[p]![n] = end;
      if (at === wanted.length) return lengths;
    }
  }
  return none;
}
