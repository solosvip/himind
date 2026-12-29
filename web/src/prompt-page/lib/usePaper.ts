// 没有配图的一格是一张写着字的纸：字越少、纸越大，字号就越大，正好铺满；最小一号也写不下的往下淡掉。
// 一共几号写在 pictureCell.css（data-size），没写的是最小那一号。搜着的时候都用最小的：几格一样大，搜到的那句周围多露几个字。
import { useLayoutEffect, useRef, useState, type RefObject } from 'react';
import type { Prompt } from '../../bridge';
import type { Fills } from '../../prompts';

/** 最大是第几号；大一号的字底下和名字那一行之间至少空多少，空不出来的用小一号 */
const LARGEST = 4, AIR = 12;

export interface PaperSpace {
  /** 有配图的不是纸 */
  on: boolean;
  finding: boolean;
  width: number;
  /** 字能写到多高 */
  room: number;
  /** 写的是什么：换了重新挑 */
  prompt: Prompt;
  fills: Fills | undefined;
}

export function usePaper(words: RefObject<HTMLElement | null>, { on, finding, width, room, prompt, fills }: PaperSpace): { size: number; more: boolean } {
  const [paper, setPaper] = useState({ size: 0, more: false }), last = useRef(0);
  useLayoutEffect(() => {
    const el = words.current;
    if (!el || !on) return;
    const write = (size: number) => {
      if (size) el.dataset.size = String(size);
      else delete el.dataset.size;
      return size;
    };
    // 写得下；大一号的还不能有一个词宽过这一行，不然会从词中间折断
    const fits = (size: number) => {
      write(size);
      return size ? el.offsetHeight <= room - AIR && el.scrollWidth <= el.clientWidth : el.offsetHeight <= room;
    };
    el.dataset.measure = '';
    // 从上回那一号试起：拖着窗口时多半还是它，量两回就够
    let size = finding ? 0 : last.current, full = fits(size);
    if (full && !finding) while (size < LARGEST && fits(size + 1)) size++;
    while (!full && size) full = fits(--size);
    last.current = write(size);
    delete el.dataset.measure;
    setPaper((was) => (was.size === size && was.more === !full ? was : { size, more: !full }));
  }, [words, on, finding, width, room, prompt, fills]);
  return paper;
}
