// 一句原话在页上哪里：只回它自己那一处。空白、网址开头的 https:// 不算，跨几段、几行的也找得到。
// 原话照标点拆成一小句一小句，先找最长的那一句，别的在它前后挨着找：中间夹着译文、时间、图注不要紧，
// 「步骤：」这样的短句也不会标到别的话上。

/** 在第几段、从第几个字到第几个字 */
export interface Spot {
  run: number;
  from: number;
  to: number;
}

type Span = readonly [from: number, to: number];

const SMALL = /[^，,；;。！？!?：:]+[，,；;。！？!?：:]*/g;
const GAPS = /https?:\/\/(?:www\.)?|[\s\u200B-\u200D\u2060\uFE0F\uFEFF]+/g;
/** 上一小句完了，隔这么多字以内的才算挨着 */
const NEAR = 600;
/** 找到的不到一半当没找到：全文还没到，或者这一页上本来就没有 */
const ENOUGH = 0.5;

/** 去掉空白；at 是留下的每个字原来是第几个 */
function squeeze(text: string): { letters: string; at: number[] } {
  let letters = '', from = 0;
  const at: number[] = [];
  const keep = (to: number) => {
    letters += text.slice(from, to);
    for (let i = from; i < to; i++) at.push(i);
  };
  for (const gap of text.matchAll(GAPS)) {
    keep(gap.index);
    from = gap.index + gap[0].length;
  }
  keep(text.length);
  return { letters, at };
}

/** 从找到的那一小句往后、往前，把挨着的几小句也找出来 */
function around(page: string, pieces: readonly string[], anchor: number, at: number): Span[] {
  const spans: Span[] = [[at, at + pieces[anchor]!.length]];
  let edge = spans[0]![1];
  for (const piece of pieces.slice(anchor + 1)) {
    const next = page.slice(edge, edge + NEAR + piece.length).indexOf(piece);
    if (next < 0) continue;
    spans.push([edge + next, edge + next + piece.length]);
    edge += next + piece.length;
  }
  edge = at;
  for (const piece of pieces.slice(0, anchor).reverse()) {
    const from = Math.max(0, edge - NEAR - piece.length);
    const last = page.slice(from, edge).lastIndexOf(piece);
    if (last < 0) continue;
    edge = from + last;
    spans.unshift([edge, edge + piece.length]);
  }
  return spans;
}

const lengthOf = (spans: readonly Span[]) => spans.reduce((sum, [from, to]) => sum + to - from, 0);

/** 最像的那一处；不到一半是空的 */
function bestIn(page: string, pieces: readonly string[]): Span[] {
  const whole = pieces.reduce((sum, piece) => sum + piece.length, 0);
  const longFirst = pieces.map((_, i) => i).sort((a, b) => pieces[b]!.length - pieces[a]!.length);
  for (const anchor of longFirst) {
    let best: Span[] = [];
    for (let at = page.indexOf(pieces[anchor]!); at >= 0; at = page.indexOf(pieces[anchor]!, at + 1)) {
      const spans = around(page, pieces, anchor, at);
      if (lengthOf(spans) > lengthOf(best)) best = spans;
      if (lengthOf(best) === whole) break;
    }
    if (lengthOf(best) >= whole * ENOUGH) return best;
  }
  return [];
}

/** texts 是页上一段一段的字，照先后；lines 是原话一行一行的 */
export function placeOf(texts: readonly string[], lines: readonly string[]): Spot[] {
  const pieces = lines.flatMap((line) => squeeze(line).letters.match(SMALL) ?? []);
  if (!pieces.length) return [];
  const runs = texts.map(squeeze);
  const joined: Span[] = [];
  for (const span of bestIn(runs.map((run) => run.letters).join(''), pieces)) {
    const last = joined.at(-1);
    if (last && last[1] === span[0]) joined[joined.length - 1] = [last[0], span[1]];
    else joined.push(span);
  }
  let start = 0;
  return runs.flatMap(({ at }, run) => {
    const mine = joined.flatMap(([from, to]): Spot[] => {
      const a = Math.max(from - start, 0), b = Math.min(to - start, at.length);
      return a < b ? [{ run, from: at[a]!, to: at[b - 1]! + 1 }] : [];
    });
    start += at.length;
    return mine;
  });
}
