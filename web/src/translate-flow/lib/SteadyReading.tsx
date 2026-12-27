// 翻译一段段换上中文时，正在读的那一行留在原处：中文比外文短，上面的段换掉以后整页会往上缩，不补的话眼前的字就被带走了。
// 换之前记下看得见的头一段停在哪（getSnapshotBeforeUpdate：React 改页面之前的那一刻），换好以后差多少滚多少。
// 停在最上面、上面没有东西变短的不动。刚换上中文的段淡入一下，看得出是哪几段换了。
import { Component, createRef } from 'react';
import { animate, reducedMotion, scrollParent, tokenMs } from '../../parts';

/** 能当记号的：一段一段的字、一条评论 */
const BLOCKS = 'p, li, h1, h2, h3, h4, h5, h6, pre, blockquote, td, .tweet-detail-text, .tw-text';
/** 刚换上的从多淡开始 */
const FROM = 0.25;

interface Snapshot {
  scroller: HTMLElement;
  /** 看得见的头一段、那时停在哪 */
  first: { el: HTMLElement; top: number } | null;
  /** 看得见的每一段、那时写着什么 */
  shown: Map<HTMLElement, string>;
}

/** at：翻到哪了，变了就是要换字了 */
export class SteadyReading extends Component<{ at: string }> {
  private readonly mark = createRef<HTMLSpanElement>();

  override getSnapshotBeforeUpdate(before: { at: string }): Snapshot | null {
    if (before.at === this.props.at) return null;
    const scroller = scrollParent(this.mark.current);
    if (!scroller) return null;
    // 浏览器自己也会补的（Chrome）先关掉，免得补两回
    scroller.style.overflowAnchor = 'none';
    const box = scroller.getBoundingClientRect();
    let top = box.top + (parseFloat(getComputedStyle(scroller).paddingTop) || 0);
    const pinned = scroller.querySelector('[data-pinned]')?.getBoundingClientRect();
    if (pinned) top = Math.max(top, pinned.bottom);
    let first: Snapshot['first'] = null;
    const shown = new Map<HTMLElement, string>();
    for (const el of scroller.querySelectorAll<HTMLElement>(BLOCKS)) {
      const at = el.getBoundingClientRect();
      if (at.height === 0 || at.bottom <= top) continue;
      if (at.top >= box.bottom) break;
      if (!first || (first.top < top && at.top >= top)) first = { el, top: at.top };
      shown.set(el, el.textContent ?? '');
    }
    return { scroller, first, shown };
  }

  override componentDidUpdate(_before: { at: string }, _state: unknown, snapshot: Snapshot | null) {
    if (!snapshot) return;
    const { scroller, first, shown } = snapshot;
    if (first?.el.isConnected && scroller.scrollTop > 0) {
      const off = first.el.getBoundingClientRect().top - first.top;
      if (Math.abs(off) > 0.5) scroller.scrollTop += off;
    }
    if (reducedMotion()) return;
    for (const [el, text] of shown) {
      if (el.isConnected && el.textContent !== text) animate(el, [{ opacity: FROM }, { opacity: 1 }], { duration: tokenMs('--t-control'), easing: 'ease-out' });
    }
  }

  override render() {
    return <span ref={this.mark} hidden />;
  }
}
