// 框选（第 1 段第 16 张工单，照新原型 行为.js 的 marquee）：在列表空白处（滚动区、长列表本身，不是行、资料卡、说明这些有东西的地方）按下拖动，画一个框，
// 框到的行选上；按着 ⌘ 开始拖是加在原来选着的上面。挪不到 4 像素算点了一下，不框。
// 只看画出来的那几十行（长列表只画看得见的），框跟着手、不跟着滚。
import { useEffect, useRef, type RefObject } from 'react';
import './picked.css';

/** 挪多少以后才算开始框 */
const START = 4;

/** page：这一页（换页时列表那一栏是新画的，跟着它重新接上）；null 是不框（设置、作者目录）。onBox(框到的编号, 按着 ⌘, 松手了) */
export function useMarquee(scroller: RefObject<HTMLElement | null>, page: string | null, onBox: (hit: number[], additive: boolean, done: boolean) => void) {
  const latest = useRef(onBox);
  latest.current = onBox;

  useEffect(() => {
    const area = scroller.current;
    if (!area || page === null) return;
    const down = (event: PointerEvent) => {
      if (event.button !== 0 || !(event.target instanceof Element)) return;
      // 只在空白处：作者资料卡、废纸篓那一行说明上按下去是选字
      const blank = event.target === area || event.target.matches('.long-list, .long-list > div:empty, .row-list');
      if (!blank) return;
      // 点在滚动条上不算
      if (event.clientX >= area.getBoundingClientRect().left + area.clientWidth) return;
      const [x0, y0] = [event.clientX, event.clientY];
      const additive = event.metaKey;
      let box: HTMLDivElement | null = null;
      let hit: number[] = [];
      const move = (now: PointerEvent) => {
        const [left, top] = [Math.min(x0, now.clientX), Math.min(y0, now.clientY)];
        const [width, height] = [Math.abs(now.clientX - x0), Math.abs(now.clientY - y0)];
        if (!box) {
          if (width < START && height < START) return;
          box = document.createElement('div');
          box.className = 'marquee';
          document.body.append(box);
          getSelection()?.removeAllRanges();
        }
        Object.assign(box.style, { left: `${left}px`, top: `${top}px`, width: `${width}px`, height: `${height}px` });
        hit = [...area.querySelectorAll<HTMLElement>('.list-row[data-item-id]')]
          .filter((row) => {
            const r = row.getBoundingClientRect();
            return r.bottom > top && r.top < top + height && r.right > left && r.left < left + width;
          })
          .map((row) => Number(row.dataset.itemId));
        latest.current(hit, additive, false);
      };
      const up = () => {
        window.removeEventListener('pointermove', move);
        window.removeEventListener('pointerup', up);
        window.removeEventListener('pointercancel', up);
        if (!box) return;
        box.remove();
        latest.current(hit, additive, true);
      };
      // 拖的时候不选字
      event.preventDefault();
      window.addEventListener('pointermove', move);
      window.addEventListener('pointerup', up);
      window.addEventListener('pointercancel', up);
    };
    area.addEventListener('pointerdown', down);
    return () => area.removeEventListener('pointerdown', down);
  }, [scroller, page]);
}
