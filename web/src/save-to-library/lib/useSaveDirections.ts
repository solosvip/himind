// 小窗和进度窗口列拆解方向用的那几样：名称、图标、开没开、适用什么内容。要到以前是 undefined；要不到时带着为什么。
import { useMemo } from 'react';
import type { WindowShell } from '../../bridge';
import { directionIcon, type IconName } from '../../icons';
import { GROWS, labelOf, thingOf, useDirections } from '../../knowledge';
import type { SaveDirection } from './choose';

export function useSaveDirections(shell: WindowShell, active: boolean): {
  list: readonly SaveDirection[] | undefined;
  loading: boolean;
  lost: string | null;
  /** 长到知识树的那一样的图标 */
  tree: IconName;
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
  const tree = directionIcon(held?.directions.find((one) => one.onTree)?.icon ?? 'book');
  return { list, loading: directions?.phase === 'loading', lost, tree, again };
}
