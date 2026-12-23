// 侧栏最上面那几格来源（界面整理第 04 张，2026-12-22 用户看小样定）：一个来源一格，上面图标、下面名字，一排四个；
// 只有一两个来源时靠左排，多了往下折行。原来一个来源一行，来源越收越多，下面的分类被挤到看不见的地方。
// 一共几条不写在格子里，鼠标停上去说（「公众号 · 6 条」和它的 ⌘ 几）；正看着的那一格垫浅灰。
import type { Source } from '../../sources';
import { Icon } from '../../icons';
import './sourceGrid.css';

export interface SourceGridProps {
  sources: readonly Source[];
  /** 正看着哪个来源（在知识库、设置里时都不是） */
  current: string | null;
  totals: ReadonlyMap<string, number> | undefined;
  /** 第一格是 ⌘ 几（知识库露出来时它占了 ⌘1） */
  firstSlot: number;
  onOpen(id: string): void;
}

const LAST_SLOT = 9;

export function SourceGrid({ sources, current, totals, firstSlot, onOpen }: SourceGridProps) {
  return (
    <div className="sb-sources" role="group" aria-label="收藏">
      {sources.map((one, k) => {
        const count = totals?.get(one.id) ?? 0;
        const slot = firstSlot + k;
        return (
          <button
            key={one.id}
            type="button"
            className="sb-source part-focus"
            data-source={one.id}
            data-count={count}
            aria-label={`${one.name}，${count} 条`}
            aria-current={one.id === current ? 'page' : undefined}
            data-tip={`${one.name} · ${count} 条`}
            data-tip-key={slot <= LAST_SLOT ? `⌘${slot}` : undefined}
            onClick={() => onOpen(one.id)}
          >
            <span className="sb-source-icon">
              <Icon name={one.icon} size="lg" />
            </span>
            <span className="sb-source-name">{one.name}</span>
          </button>
        );
      })}
    </div>
  );
}
