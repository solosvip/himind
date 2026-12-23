// 清单里一条差异的样子（第 1 步的清单、确认那一步的清单共用）：来源的图标、标题，下面一行小字（来源、有什么、多大、什么时候、在哪几个备份位置里），
// 原网站已没有的、没做成的原因标红接在小字后面。
import { useMemo } from 'react';
import { Icon } from '../../icons';
import { tokenPx } from '../../parts';
import { sourceById } from '../../sources';
import type { Difference } from './model';
import { lineText, type PlaceNames } from './texts';

export function DiffText({ one, now, names, problem }: { one: Difference; now: Date; names: PlaceNames; problem: string | null }) {
  return (
    <>
      <Icon name={sourceById(one.source)?.icon ?? 'doc'} size="md" />
      <span className="tidy-row-text">
        <span className="tidy-row-title">{one.title}</span>
        <span className="tidy-row-line">
          {lineText(one, now, names)}
          {one.lost && <span className="tidy-lost">原网站已不存在</span>}
          {problem && <span className="tidy-lost">{problem}</span>}
        </span>
      </span>
    </>
  );
}

/** 清单一行多高（令牌 --h-tidy-row）：长列表先照它估，画出来再量 */
export const useRowHeight = () => useMemo(() => tokenPx('--h-tidy-row'), []);
