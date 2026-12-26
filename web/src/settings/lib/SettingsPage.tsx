// 设置的右边（第 21 张工单）：一组组浅灰分组块直接放在纸上，那一栏最宽 settings-w 加两边留白（DESIGN.md「八、零件」设置）。
// 地址里写的是哪一页就画哪一页；后台没开时顶上说一句，各组自己变成点不了、写着为什么（改了也存不上，不装作存好了）。
// 有哪几页、分哪几组在 tabs.ts。「高级」平常藏着（advanced.ts）。
import { useEffect } from 'react';
import type { WindowShell } from '../../bridge';
import { navGo, type Page } from '../../nav';
import { AboutTab } from './AboutTab';
import { AdvancedTab } from './AdvancedTab';
import { AIFeaturesTab } from './AIFeaturesTab';
import { AppearanceTab } from './AppearanceTab';
import { BackupTab } from './BackupTab';
import { CollectTab } from './CollectTab';
import { KnowledgeTab } from './KnowledgeTab';
import { useFirstLook } from './firstLook';
import { GitHubTab } from './GitHubTab';
import { LibraryTab } from './LibraryTab';
import { ModelsTab } from './ModelsTab';
import { ReadersGroup } from './ReadersGroup';
import { SharingGroup } from './SharingGroup';
import { ShortcutsTab } from './ShortcutsTab';
import { StatsTab } from './StatsTab';
import { settingsInner, settingsSpot, settingsTab } from './settingsHome';
import { SHORTCUTS, type Tab } from './tabs';
import './settings.css';

export function SettingsPage({ shell, tab, page, online }: { shell: WindowShell; tab: Tab; page: Page; online: boolean | null }) {
  // 换一页整块重挂（App 里照地方给的 key），所以每一页各等各的数据
  const { root, hidden } = useFirstLook();
  const spot = settingsSpot(page);
  // 等这一页的数据都回来、高度定了再滚，不然滚到的位置不对
  useEffect(() => {
    if (!hidden && spot) root.current?.querySelector(`[data-group="${spot}"]`)?.scrollIntoView({ block: 'start' });
  }, [hidden, spot, root]);
  return (
    <div ref={root} className="settings" data-tab={tab.name} data-waiting={hidden ? '' : undefined}>
      {online === false && (
        <p className="set-offline" role="status">
          无法连接后台，设置暂时无法保存；后台恢复后会自动重新连接。
        </p>
      )}
      {tab.name === '收集' && (
        <CollectTab
          shell={shell}
          online={online}
          inner={settingsInner(page)}
          onInner={(to) => navGo(settingsTab(to ?? tab.name), { root: true })}
        />
      )}
      {tab.name === 'AI 功能' && <AIFeaturesTab shell={shell} online={online} />}
      {tab.name === '知识库' && <KnowledgeTab shell={shell} online={online} />}
      {tab.name === 'GitHub' && <GitHubTab shell={shell} online={online} />}
      {tab.name === '模型' && <ModelsTab shell={shell} online={online} />}
      {tab.name === '给其他 AI 用' && (
        <>
          <ReadersGroup shell={shell} online={online} />
          <SharingGroup shell={shell} online={online} />
        </>
      )}
      {tab.name === '统计' && <StatsTab shell={shell} online={online} />}
      {tab.name === '资料库' && <LibraryTab shell={shell} online={online} />}
      {tab.name === '备份' && <BackupTab shell={shell} online={online} />}
      {tab.name === '外观' && <AppearanceTab />}
      {tab.name === SHORTCUTS && <ShortcutsTab />}
      {tab.name === '关于' && <AboutTab />}
      {tab.advanced && <AdvancedTab shell={shell} online={online} />}
    </div>
  );
}
