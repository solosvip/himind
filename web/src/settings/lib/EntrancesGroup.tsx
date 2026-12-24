// 「收集」页的「从哪里存进来」一组（界面整理第 07 张）：Chrome 插件、iPhone、Telegram、GitHub 星标各一行，左边一个状态标记、一句现在怎样，
// 右边「管理」（还没设的写「设置」）点进它自己那一页（EntrancePage）。
// 网页圆钮只有一个开关，就在这一行开关；在网页上右键关掉的网站接着往下列，能恢复（WebDotRows）。
// 开着这一页时隔一会儿问一次：插件连上、手机上发了第一句话，这里跟着变。
import type { Settings, WindowShell } from '../../bridge';
import { Button, StatusMark, type MarkState } from '../../parts';
import { pangu } from '../../shared';
import type { Entrance } from './entrances';
import { botEntrance, phoneEntrance, pluginEntrance, starsEntrance, type EntranceLine } from './entranceText';
import { Group } from './Group';
import { useNow } from './useNow';
import { useRemote, valueOf, type RemoteHandle } from './useRemote';
import { WebDotRows } from './WebDotRows';

const POLL = 5000;
const MARK: Record<EntranceLine['state'], MarkState> = { on: 'done', attention: 'attention', off: 'idle' };

export function EntrancesGroup({ shell, online, settings, onOpen }: {
  shell: WindowShell;
  online: boolean | null;
  settings: RemoteHandle<Settings>;
  onOpen(which: Entrance): void;
}) {
  const plugin = useRemote('插件', () => shell.settings.plugin(), { online, every: POLL });
  const phone = useRemote('收件箱', () => shell.phone.inbox(), { online, every: POLL });
  const bot = useRemote('Telegram', () => shell.phone.bot(), { online, every: POLL });
  const stars = useRemote('GitHub 星标', () => shell.stars.read(), { online, every: POLL });
  const now = useNow(POLL);
  const rows: { which: Entrance; label: string; line: EntranceLine }[] = [
    { which: '浏览器插件', label: 'Chrome 插件「保存一切」', line: pluginEntrance(valueOf(plugin.remote), now) },
    { which: 'iPhone', label: 'iPhone 快捷指令', line: phoneEntrance(valueOf(phone.remote), now) },
    { which: 'Telegram', label: 'Telegram 机器人', line: botEntrance(valueOf(bot.remote), now) },
    { which: 'GitHub 星标', label: 'GitHub 星标', line: starsEntrance(valueOf(stars.remote), now) },
  ];
  return (
    <Group title="从哪里存进来" data-group="从哪里存进来">
      {rows.map(({ which, label, line }) => (
        <div key={which} className="set-row" data-two="" data-row={which} data-state={line.state}>
          <StatusMark state={online === false ? 'idle' : MARK[line.state]} />
          <div className="set-text">
            <div className="set-label">{label}</div>
            <div className="set-desc">{online === false ? '无法连接后台，无法显示状态' : line.text}</div>
          </div>
          <div className="set-end">
            <Button size="sm" aria-label={pangu(`${line.state === 'off' ? '设置' : '管理'}${label}`)} onClick={() => onOpen(which)}>
              {line.state === 'off' ? '设置' : '管理'}
            </Button>
          </div>
        </div>
      ))}
      <WebDotRows shell={shell} online={online} settings={settings} />
    </Group>
  );
}
