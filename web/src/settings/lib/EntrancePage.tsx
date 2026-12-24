// 「收集」页点「管理」以后的那一页（界面整理第 07 张）：最上面一颗「收集」回去，下面是这一条入口自己的几组。
import type { WindowShell } from '../../bridge';
import { Button } from '../../parts';
import type { Entrance } from './entrances';
import { GitHubStarsGroup } from './GitHubStarsGroup';
import { PhoneGroups } from './PhoneGroups';
import { PluginGroup } from './PluginGroup';
import { TelegramGroup } from './TelegramGroup';

export function EntrancePage({ shell, online, which, onBack }: {
  shell: WindowShell;
  online: boolean | null;
  which: Entrance;
  onBack(): void;
}) {
  return (
    <>
      <div className="set-back">
        <Button size="sm" variant="plain" icon="back" onClick={onBack}>
          收集
        </Button>
      </div>
      {which === '浏览器插件' && <PluginGroup shell={shell} online={online} />}
      {which === 'iPhone' && <PhoneGroups shell={shell} online={online} />}
      {which === 'Telegram' && <TelegramGroup shell={shell} online={online} />}
      {which === 'GitHub 星标' && <GitHubStarsGroup shell={shell} online={online} />}
    </>
  );
}
