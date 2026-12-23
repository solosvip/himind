// 设置「收集」页「从哪里存进来」最后几行（网页这条线第 04 张）：普通网页右下角那颗小圆钮整个出不出现，和在网页上右键关掉了哪些网站、一个个恢复。
// 关是在网页上右键关的，设置由外面隔一会儿问一次，那边刚关的也列得出来。总开关关着时照样列着、能恢复，恢复了等打开总开关才出来。
import type { Settings, WindowShell } from '../../bridge';
import { Button, StatusMark, Switch } from '../../parts';
import { Row } from './Group';
import { valueOf, type RemoteHandle } from './useRemote';
import { useSettingsChange } from './useSettingsChange';

/** 总开关那一行；别的行用网站的域名 */
const ALL = '网页圆钮';

export function WebDotRows({ shell, online, settings }: { shell: WindowShell; online: boolean | null; settings: RemoteHandle<Settings> }) {
  const saved = valueOf(settings.remote);
  const { saving, save, whyOf } = useSettingsChange(shell, settings);

  const usable = !!saved && online !== false && !saving;
  const on = saving?.change.webDot ?? saved?.webDot;
  const reading = settings.remote.state === 'error' ? `无法读取当前设置：${settings.remote.message}` : '正在读取当前设置';
  const note = (row: string, normal: string | undefined) =>
    whyOf(row) ? <span data-tone="error">{whyOf(row)}</span> : normal;
  return (
    <>
      <div className="set-row" data-two="" data-row={ALL}>
        <StatusMark state={on && online !== false ? 'done' : 'idle'} />
        <div className="set-text">
          <div className="set-label">在网页右下角显示圆钮</div>
          <div className="set-desc">{note(ALL, on === undefined ? reading : on ? '点圆钮保存当前网页' : '关闭时，不能保存普通网页')}</div>
        </div>
        <div className="set-end">
          <Switch checked={on ?? false} label="网页圆钮" disabled={!usable} onChange={(next) => void save(ALL, { webDot: next })} />
        </div>
      </div>
      {saved?.webDotHidden.map((site) => (
        <Row key={site} label={site} desc={note(site, '不在此网站上显示')} data-row={site}>
          <Button size="sm" disabled={!usable} busy={saving?.row === site} onClick={() => void save(site, { webDotRestore: site })}>
            恢复显示
          </Button>
        </Row>
      ))}
    </>
  );
}
