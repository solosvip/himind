// 侧栏下半截在设置里换成设置的分页（新原型 设置.js 的 scope）：顶上「搜索设置」，下面按组列（AI、资料、其他，带组名）；
// 搜着的时候只列找到的几页、不带组名，找不到就说一句。在搜索框里按回车到找到的第一页；按 Esc 有字先清空（搜索框自己管）。
import { useState } from 'react';
import { navGo, SETTINGS } from '../../nav';
import { NavRow, SearchField } from '../../parts';
import { findTabs, groupedTabs, type Tab } from './tabs';
import './settings.css';

/** later：本地处理露不露（Shell.later；本地模型从搜索第 04 张起一直露） */
export function SettingsNav({ current, later = false }: { current: Tab; later?: boolean }) {
  const [query, setQuery] = useState('');
  const open = (tab: Tab) => navGo({ source: SETTINGS, path: [tab.name] }, { root: true });
  const found = query.trim() ? findTabs(query, later) : null;
  const row = (tab: Tab) => (
    <NavRow key={tab.name} icon={tab.icon} label={tab.name} data-tab={tab.name} selected={tab.name === current.name} onClick={() => open(tab)} />
  );
  return (
    <div className="set-nav">
      <div className="set-nav-top">
        <SearchField
          label="搜索设置"
          placeholder="搜索设置"
          surface="glass"
          value={query}
          onChange={setQuery}
          onKeyDown={(event) => {
            if (event.key === 'Enter' && found?.[0]) open(found[0]);
          }}
        />
      </div>
      <div className="set-nav-list">
        {found === null ? (
          groupedTabs(later).map(({ group, tabs }) => [
            <div key={`sec-${group}`} className="set-nav-sec">
              {group}
            </div>,
            ...tabs.map(row),
          ])
        ) : found.length > 0 ? (
          found.map(row)
        ) : (
          <p className="set-nav-empty" role="status">{`没有与「${query.trim()}」相关的设置`}</p>
        )}
      </div>
    </div>
  );
}
