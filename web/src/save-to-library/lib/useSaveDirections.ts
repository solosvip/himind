// 小窗和进度窗口列拆解方向用的那几样：名称、图标、开没开、适用什么内容。要到以前是 undefined；要不到时带着为什么。
import { useMemo } from 'react';
import type { WindowShell } from '../../bridge';
import { directionIcon, type IconName } from '../../icons';
import { GROWS, labelOf, thingOf, useDirections } from '../../knowledge';

/** 小窗里列的一个方向（图标是网页里有的那个名字） */
export interface SaveDirection {
  id: string;
  /** 勾选那一行怎么叫它 */
  name: string;
  /** 名字后面跟的一句：勾上会怎样。名字说得清的没有 */
  note: string | null;
  /** 进度里它拆出来的东西怎么叫 */
  thing: string;
  icon: IconName;
  on: boolean;
  /** 适用什么内容：悬停在这一行上时说 */
  when: string;
}

export function useSaveDirections(shell: WindowShell, active: boolean): {
  list: readonly SaveDirection[] | undefined;
  loading: boolean;
  lost: string | null;
  again(): void;
} {
  const { directions, again } = useDirections(shell, active);
  const held = directions?.phase === 'ready' ? directions.value : undefined;
  const list = useMemo(
    () =>
      held?.directions.map((one) => ({
        ...{ id: one.id, name: labelOf(one), note: one.onTree ? GROWS : null, thing: thingOf(one) },
        // himind 自己读进知识树的，不用再挑这一个
        ...{ icon: directionIcon(one.icon), on: one.on && !(held.studies && one.onTree), when: one.when },
      })),
    [held],
  );
  const lost = directions?.phase === 'failed' ? (directions.offline ? '无法连接后台' : directions.message) : null;
  return { list, loading: directions?.phase === 'loading', lost, again };
}
