// 设置的「收集」页（界面整理第 07 张，2026-12-22 用户定）：内容怎么进 himind，一页看全——
// 「从哪里存进来」：Chrome 插件、iPhone、Telegram、GitHub 星标、网页圆钮各一行，连没连上一眼看到，「管理」点进去是它自己那一页（EntrancePage）；
// 「来源」：一个网站一行的总表（SourcesGroup）；最下面是图片清晰度。
// inner：地址里写着点进了哪一条。设置里换着看哪一页不算一步（2026-11-18 用户定），所以回来用页面最上面的「收集」，工具栏的返回照旧出设置。
import type { WindowShell } from '../../bridge';
import { EntrancePage } from './EntrancePage';
import type { Entrance } from './entrances';
import { EntrancesGroup } from './EntrancesGroup';
import { ImageQuality } from './ImageQuality';
import { SourcesGroup } from './SourcesGroup';
import { useRemote } from './useRemote';

/** 开着这一页时隔多久问一次：在网页上右键关掉的网站也跟着列出来 */
const POLL = 5000;

export function CollectTab({ shell, online, inner, onInner }: {
  shell: WindowShell;
  online: boolean | null;
  inner: Entrance | null;
  onInner(to: Entrance | null): void;
}) {
  const settings = useRemote('设置', () => shell.settings.read(), { online, every: POLL });
  if (inner) return <EntrancePage shell={shell} online={online} which={inner} onBack={() => onInner(null)} />;
  return (
    <>
      <EntrancesGroup shell={shell} online={online} settings={settings} onOpen={onInner} />
      <SourcesGroup shell={shell} online={online} settings={settings} />
      <ImageQuality shell={shell} online={online} settings={settings} />
    </>
  );
}
