// 一样自动做的事的开关（待定第 302 张）：关了只等用户点，手动的那一半照旧。「AI 功能」里接在各自那样功能下面，选了模型才有；恢复演练的在「备份」。
import type { Automatic, WindowShell } from '../../bridge';
import { Switch } from '../../parts';
import { Row } from './Group';
import { useRemote, valueOf } from './useRemote';
import { useSettingsChange } from './useSettingsChange';

export function AutomaticRow({ shell, online, which, name, desc }: {
  shell: WindowShell;
  online: boolean | null;
  which: Automatic;
  name: string;
  /** 开着、关着各写一句 */
  desc(on: boolean): string;
}) {
  const settings = useRemote('设置', () => shell.settings.read(), { online });
  const { saving, save, whyOf } = useSettingsChange(shell, settings);
  const saved = valueOf(settings.remote);
  const on = saving?.change.automatic?.[which] ?? saved?.automatic[which] ?? true, why = whyOf(name);
  return (
    <Row label={name} desc={why ? <span data-tone="error">{why}</span> : desc(on)} data-row={name}>
      <Switch
        checked={on}
        label={name}
        disabled={!saved || online === false || saving !== null}
        onChange={(next) => void save(name, { automatic: { [which]: next } })}
      />
    </Row>
  );
}
