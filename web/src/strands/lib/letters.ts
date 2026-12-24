// 名字从一页飞到另一页：前一页是竖着的小字，后一页是横着的大字，一个字一个字量好位置，才能边走边转、边变大。
// measure 从页面上量（要浏览器），飞的时候画在走动那张画布上（tween.ts），两头真的字先藏着。
import { mix } from './curve';
import type { Canvas } from './draw';

export interface Letter {
  text: string;
  /** 正中间在窗口的哪儿 */
  x: number;
  y: number;
  size: number;
  /** 竖排里的西文是躺着的：转了多少（弧度） */
  turn: number;
  /** 基线离正中间多远 */
  drop: number;
  /** 照这个字号写的 CSS font */
  font(size: number): string;
  color: string;
  alpha: number;
}

export interface LetterPair {
  text: string;
  from: Letter;
  to: Letter;
  /** 字先照两头里大的那个字号写，再缩：不会糊 */
  size: number;
  fonts: readonly [string, string];
  delay: number;
}

/** 前后两个名字的字一对一；字数对不上（两页写的不是同一句）就不飞 */
export function pairLetters(from: readonly Letter[], to: readonly Letter[]): LetterPair[] {
  if (!from.length || from.length !== to.length) return [];
  // 只淡出或淡进的名字整个一起走：一个一个起步，半路会排成台阶
  const together = [from, to].some((end) => end.every((letter) => !letter.alpha));
  // 走在前头的字先动（往右走就从末一个起）：后动的落开一点，不会叠到一起
  const rightward = to[0]!.x > from[0]!.x;
  return from.map((letter, i) => {
    const next = to[i]!;
    const size = Math.max(letter.size, next.size);
    const turn = rightward ? from.length - 1 - i : i;
    const delay = together ? 0 : (size > 24 ? 0.05 : 0.14) * (turn / from.length);
    return { text: letter.text, from: letter, to: next, size, fonts: [letter.font(size), next.font(size)], delay };
  });
}

/** at 收到这个字晚多少起步，回它走到第几成 */
export function drawLetters(ctx: Canvas, pairs: readonly LetterPair[], at: (delay: number) => number, ratio: number): void {
  ctx.save();
  ctx.textAlign = 'center';
  ctx.textBaseline = 'alphabetic';
  for (const { text, from: a, to: b, size, fonts, delay } of pairs) {
    const e = at(delay);
    const scale = mix(a.size, b.size, e) / size;
    const turn = mix(a.turn, b.turn, e);
    const [cos, sin] = [Math.cos(turn) * scale * ratio, Math.sin(turn) * scale * ratio];
    ctx.setTransform(cos, sin, -sin, cos, mix(a.x, b.x, e) * ratio, mix(a.y, b.y, e) * ratio);
    ctx.fillStyle = e < 0.5 ? a.color : b.color;
    const drop = mix(a.drop, b.drop, e) / scale;
    // 粗细不一样的两种字叠着换：一个淡出、一个淡进
    const looks = [
      [fonts[0], (1 - e) * a.alpha],
      [fonts[1], e * b.alpha],
    ] as const;
    for (const [font, alpha] of looks) {
      if (alpha <= 0.01) continue;
      ctx.font = font;
      ctx.globalAlpha = alpha;
      ctx.fillText(text, 0, drop);
    }
  }
  ctx.restore();
  ctx.globalAlpha = 1;
}

/** 竖排里照样站着的字：中文、全角标点；别的（西文、数字）躺下 */
const UPRIGHT = /[⺀-鿿豈-﫿＀-￯　-〿]/;

let ruler: CanvasRenderingContext2D | null = null;

/** 量一块字里每个字在窗口的哪儿 */
export function measureLetters(element: HTMLElement): Letter[] {
  const style = getComputedStyle(element);
  const size = parseFloat(style.fontSize);
  const vertical = style.writingMode.startsWith('vertical');
  // 量的这一刻就记下来：这份样式是现查的，那一页撤掉以后什么都查不到，画字时就沿用了上一个字号
  const { fontWeight, fontFamily, color } = style;
  const font = (px: number) => `${fontWeight} ${px}px ${fontFamily}`;
  ruler ??= document.createElement('canvas').getContext('2d')!;
  ruler.font = font(size);
  const ascent = ruler.measureText('国').fontBoundingBoxAscent;
  const alpha = parseFloat(style.opacity) || 1;
  const texts = document.createTreeWalker(element, NodeFilter.SHOW_TEXT);
  const range = document.createRange();
  const out: Letter[] = [];
  while (texts.nextNode()) {
    const node = texts.currentNode as Text;
    let at = 0;
    for (const text of node.data) {
      range.setStart(node, at);
      at += text.length;
      range.setEnd(node, at);
      const box = range.getBoundingClientRect();
      if (!box.width && !box.height) continue;
      const lying = vertical && !UPRIGHT.test(text);
      const drop = vertical ? (lying ? ascent - box.width / 2 : size * 0.38) : ascent - box.height / 2;
      out.push({ text, x: box.left + box.width / 2, y: box.top + box.height / 2, size, turn: lying ? Math.PI / 2 : 0, drop, font, color, alpha });
    }
  }
  return out;
}
