// 几格一行摆几格：先照不折行摆上，真量一回放不放得下（字有多宽估不准：一样五个字宽，数字多的窄、大写字母多的宽）。
// 放得下的在那一排上记 data-whole，样式照它不折行；怎么摆都放不下，就一格一行，大字在左、小字在右。窗口宽窄变了再量。
import { useLayoutEffect, type RefObject } from 'react';

/** 挨个试：四格一行放不下，还能两格一行；三格的换成两格会空出一格，不换。most 是这么宽的一栏里一行最多几格 */
export function triesOf(cols: number, most: number): readonly number[] {
  return (cols === 4 ? [4, 2] : [cols]).filter((many) => many <= most);
}

/** cols 是最想摆几格一行，words 是这几格里的字和叶子旁边的数（换了也要再量） */
export function useCols(ref: RefObject<HTMLElement | null>, cols: number, words: string): void {
  useLayoutEffect(() => {
    const row = ref.current!;
    const set = (many: number, whole: boolean) => {
      row.dataset.cols = String(many);
      row.style.setProperty('--cols', String(many));
      row.toggleAttribute('data-whole', whole);
    };
    // 几栏的宽加起来比：按存入顺序换一步时，格子正从别处挪过来，scrollWidth 会把挪开的那一截也算进去
    const fits = (many: number) => {
      set(many, true);
      const cols = getComputedStyle(row).gridTemplateColumns.split(' ');
      return cols.reduce((sum, one) => sum + parseFloat(one), 0) < row.clientWidth + 1;
    };
    const look = () => {
      // 一栏窄了最多摆几格，写在样式里
      const most = Number(getComputedStyle(row).getPropertyValue('--most')) || cols;
      if (!triesOf(cols, most).some(fits)) set(1, false);
    };
    look();
    const watch = new ResizeObserver(look);
    watch.observe(row);
    return () => watch.disconnect();
  }, [ref, cols, words]);
}
