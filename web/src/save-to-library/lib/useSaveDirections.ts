// 小窗和进度窗口列拆解方向用的那几样：名称、图标、开没开。要到以前是 undefined。
import { useMemo } from 'react';
import type { WindowShell } from '../../bridge';
import { useDirections } from '../../knowledge';
import { directionIcon } from '../../library';
import type { SaveDirection } from './choose';

export function useSaveDirections(shell: WindowShell, active: boolean): readonly SaveDirection[] | undefined {
  const { directions } = useDirections(shell, active);
  const held = directions?.phase === 'ready' ? directions.value.directions : undefined;
  return useMemo(() => held?.map(({ id, name, icon, on }) => ({ id, name, icon: directionIcon(icon), on })), [held]);
}
