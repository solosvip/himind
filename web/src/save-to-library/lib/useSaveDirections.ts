// 小窗和进度窗口列拆解方向用的那几样：名称、图标、开没开、适用什么内容。要到以前是 undefined；要不到时带着为什么。
import { useMemo } from 'react';
import type { WindowShell } from '../../bridge';
import { useDirections } from '../../knowledge';
import { directionIcon } from '../../library';
import type { SaveDirection } from './choose';

export function useSaveDirections(shell: WindowShell, active: boolean): {
  list: readonly SaveDirection[] | undefined;
  loading: boolean;
  lost: string | null;
  again(): void;
} {
  const { directions, again } = useDirections(shell, active);
  const held = directions?.phase === 'ready' ? directions.value.directions : undefined;
  const list = useMemo(() => held?.map(({ id, name, icon, on, when }) => ({ id, name, icon: directionIcon(icon), on, when })), [held]);
  const lost = directions?.phase === 'failed' ? (directions.offline ? '无法连接后台' : directions.message) : null;
  return { list, loading: directions?.phase === 'loading', lost, again };
}
