// 改设置里的一项：点了先照点的画，存进后台以后照后台记着的；没存上退回去，说为什么（各行照自己的名字认）。
import { useState } from 'react';
import type { Settings, SettingsChange, WindowShell } from '../../bridge';
import type { RemoteHandle } from './useRemote';

export function useSettingsChange(shell: WindowShell, settings: RemoteHandle<Settings>) {
  const [saving, setSaving] = useState<{ row: string; change: SettingsChange } | null>(null);
  const [problem, setProblem] = useState<{ row: string; why: string } | null>(null);

  /** row：哪一行点的。存上了回后台现在的设置，没存上回 null */
  const save = async (row: string, change: SettingsChange): Promise<Settings | null> => {
    setSaving({ row, change });
    setProblem(null);
    const result = await shell.settings.change(change);
    setSaving(null);
    if (!result.ok) {
      setProblem({ row, why: result.reason === 'offline' ? '无法连接后台，未能保存' : `保存失败：${result.message}` });
      return null;
    }
    settings.set(result.value);
    return result.value;
  };

  return { saving, save, whyOf: (row: string) => (problem?.row === row ? problem.why : null) };
}
