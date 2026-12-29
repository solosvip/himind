// 全文换成另一份时（原文 ⇄ 中文，提示词第 08 张）怎么换：一道柔边从上往下扫过去，扫过的是新的，前头还是旧的；正读到的那一行留在原处。
// 旧的那份就是刚从页上摘下来的那块字：分了几栏、填了什么都还在它身上，盖在原处，扫完拿走。减少动态效果时不扫，新的淡进来。
import { Component, type RefObject } from 'react';
import { reducedMotion, tokenMs, tokenPx, tokenText } from '../../parts';
import type { Face } from '../../prompts';
import { lineAt, placeOf, type LineAt } from './textLines';
import { fadeEdges } from './wordColumns';
import './faceTurn.css';

export interface FaceTurnProps {
  /** 看着哪一份 */
  face: Face;
  box: RefObject<HTMLElement | null>;
  text: RefObject<HTMLElement | null>;
}

/** 换掉以前什么样 */
interface Was {
  text: HTMLElement;
  /** 字多宽；框露着多宽、多高，滚到哪 */
  wide: number;
  width: number;
  height: number;
  scrolled: number;
  /** 框自己带的几样记号：放不放得下，上下哪头淡着 */
  marks: readonly string[];
  /** 正读到第几行；放得下、不用滚的是 null */
  line: LineAt | null;
}

const MARKS = ['data-fits', 'data-up', 'data-down'];
/** 还能往下滚多少 */
const rangeOf = (box: HTMLElement) => box.scrollHeight - box.clientHeight;

export class FaceTurn extends Component<FaceTurnProps> {
  private stop: (() => void) | null = null;

  /** React 改页面以前的那一刻：旧的还在原处，记下它停在哪 */
  override getSnapshotBeforeUpdate(before: FaceTurnProps): Was | null {
    const { face, box: { current: box }, text: { current: text } } = this.props;
    if (before.face === face || !box || !text) return null;
    const { scrollTop: scrolled, clientWidth: width, clientHeight: height } = box, range = rangeOf(box);
    // 滚到几成，读的就是全文的几成那儿：在最上面看的是头一行，滚到底看的是最后一行
    const line = scrolled && range > 0 ? lineAt(text, (scrolled / range) * text.offsetHeight) : null;
    return { text, wide: text.offsetWidth, width, height, scrolled, marks: MARKS.filter((one) => box.hasAttribute(one)), line };
  }

  override componentDidUpdate(_props: FaceTurnProps, _state: unknown, was: Was | null) {
    // 等外面几层（字分几栏、这一块多高、那一栏长到哪）都照新的摆好了再量
    if (was) queueMicrotask(() => this.turn(was));
  }

  override componentWillUnmount() {
    this.stop?.();
  }

  private turn(was: Was) {
    this.stop?.();
    const { box: { current: box }, text: { current: text } } = this.props;
    if (!box || !text) return;
    if (was.line) box.scrollTop = (placeOf(text, was.line) / text.offsetHeight) * rangeOf(box);
    fadeEdges(box);
    if (reducedMotion()) return void text.animate([{ opacity: 0 }, { opacity: 1 }], tokenMs('--t-swap'));
    const lid = document.createElement('div'), frame = lid.appendChild(document.createElement('div'));
    lid.className = 'prompt-turn';
    lid.inert = true;
    Object.assign(lid.style, { left: `${box.offsetLeft}px`, top: `${box.offsetTop}px`, width: `${was.width}px`, height: `${was.height}px` });
    frame.className = 'prompt-box';
    for (const one of was.marks) frame.setAttribute(one, '');
    was.text.style.width = `${was.wide}px`;
    frame.append(was.text);
    box.parentElement!.append(lid);
    frame.scrollTop = was.scrolled;

    const soft = tokenPx('--sp-48'), high = Math.max(was.height, box.clientHeight);
    const timing = { duration: tokenMs('--t-layout'), easing: tokenText('--ease-walk') };
    const run = (el: HTMLElement, from: number) => el.animate([{ '--prompt-turn': `${from - soft}px` }, { '--prompt-turn': `${from + high}px` }], timing);
    text.dataset.turning = '';
    const runs = [run(lid, 0), run(text, box.scrollTop)];
    this.stop = () => {
      this.stop = null;
      for (const one of runs) one.cancel();
      lid.remove();
      delete text.dataset.turning;
    };
    runs[0]!.onfinish = this.stop;
  }

  override render() {
    return null;
  }
}
