// 列表和详情之间的分隔线（DESIGN.md「布局」，照新原型 外壳.js）：按住拖改的是列表想要的宽度，详情吃掉剩下的；
// 列表最窄 list-min-w（侧栏收着时再宽出红绿灯和「显示侧栏」那一截，layout.ts 的 listMin），最宽拖到详情剩最窄（detail-min-w）为止。双击回到默认的 648。
// 它竖着穿过工具栏那一条，所以标成按钮区（data-band-control）：在那一截按住是拖分隔线，不是拖窗口。
// 键盘也能用（AGENTS.md B 段无障碍基线）：Tab 停到它上面，← → 每次挪一档（sp-16），Home、End 到最窄、最宽，↩ 回到默认（和双击一样）。
// 公众号原版（2026-12-09 用户定也能拖，和推文一样）：拖的也是列表多宽、单独记，连着记下当时原版那一栏多宽（layout.ts 的 fitPage）；
// 列表最窄照 list-page-min-w，双击回到默认的 648。GitHub 也单独记，保住的是拖出来的详情多宽（fitProject），双击回到详情 552。
import { useState } from 'react';
import { tokenPx } from '../../parts';
import { listMin, type Layout, type PageWanted } from './layout';
import { layoutSizes } from './useWindow';

export interface DividerProps {
  /** 现在列表、详情各多宽 */
  list: number;
  detail: number;
  /** 公众号原版：列表最窄照 list-page-min-w */
  original: boolean;
  /** 侧栏开着还是收着（收着时列表最窄再宽出一截） */
  sidebar: Layout['sidebar'];
  /** 拖出来的列表宽度；null 是双击回到默认 */
  onWant(width: number | null): void;
  /** 开始拖、拖完（拖的时候各栏不带动画、整扇窗口是左右箭头） */
  onDragging(dragging: boolean): void;
}

/** 拖分隔线拖出来的宽度：推文这些来源记列表多宽（listWanted），公众号原版（pageWanted）、GitHub（projectWanted）各自单独记列表多宽和当时详情多宽；
 *  报告的正文多宽也另记（beside）。null 是没拖过、双击回到默认。want(谁, total)：交给 Divider 的 onWant，分隔线报的是列表多宽，后两样连着记下详情多宽（total 是列表加详情一共多宽） */
export function useDividerWant(beside: boolean) {
  const [lists, setLists] = useState<{ list: number | null; report: number | null }>({ list: null, report: null }), which = beside ? 'report' : 'list';
  const [pageWanted, setPageWanted] = useState<PageWanted | null>(null);
  const [projectWanted, setProjectWanted] = useState<PageWanted | null>(null);
  const want = (who: 'list' | 'page' | 'project', total: number) => (list: number | null) => {
    if (who === 'list') return setLists((was) => ({ ...was, [which]: list }));
    (who === 'page' ? setPageWanted : setProjectWanted)(list === null ? null : { list, detail: total - list });
  };
  return { wanted: { listWanted: lists[which], pageWanted, projectWanted }, want };
}

export function Divider({ list, detail, original, sidebar, onWant, onDragging }: DividerProps) {
  const min = listMin(layoutSizes(), sidebar === 'closed', original);
  const max = Math.max(min, list + detail - tokenPx('--detail-min-w'));
  const clamp = (width: number) => Math.round(Math.min(max, Math.max(min, width)));
  return (
    <div
      className="divider"
      role="separator"
      aria-orientation="vertical"
      aria-label="列表的宽度"
      aria-valuenow={list}
      aria-valuemin={min}
      aria-valuemax={max}
      tabIndex={0}
      data-band-control=""
      onKeyDown={(event) => {
        if (event.metaKey || event.altKey || event.ctrlKey) return;
        const step = tokenPx('--sp-16');
        const to: Record<string, number | null> = { ArrowLeft: clamp(list - step), ArrowRight: clamp(list + step), Home: min, End: max, Enter: null };
        if (!(event.key in to)) return;
        event.preventDefault();
        onWant(to[event.key] ?? null);
      }}
      onPointerDown={(event) => {
        if (event.button !== 0) return;
        event.preventDefault();
        const bar = event.currentTarget;
        bar.setPointerCapture(event.pointerId);
        const x0 = event.clientX;
        const move = (e: PointerEvent) => onWant(clamp(list + e.clientX - x0));
        const end = () => {
          bar.removeEventListener('pointermove', move);
          bar.removeEventListener('pointerup', end);
          bar.removeEventListener('pointercancel', end);
          onDragging(false);
        };
        bar.addEventListener('pointermove', move);
        bar.addEventListener('pointerup', end);
        bar.addEventListener('pointercancel', end);
        onDragging(true);
      }}
      onDoubleClick={() => onWant(null)}
    />
  );
}
