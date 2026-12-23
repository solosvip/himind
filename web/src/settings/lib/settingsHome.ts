// 打开设置到哪一页（侧栏底部的齿轮、⌘,、菜单栏「设置」）：上次看的那一页，第一次是第一页。
import { inSettings, SETTINGS, type Page } from '../../nav';
import { ENTRANCES, ENTRANCE_TITLES, type Entrance } from './entrances';
import { tabByName, type Tab } from './tabs';

let last: string | undefined;

/** 设置里换了一页就记下（App 每次画设置时叫） */
export function noteSettingsTab(page: Page) {
  if (inSettings(page)) last = page.path[0];
}

/** later：后几段的那几页露不露（Shell.later）；上次看的那一页藏着时到第一页 */
export const settingsHome = (later = false): Page => ({ source: SETTINGS, path: [tabByName(last, later).name] });

/** 直接打开设置的某一页（翻译时还没选模型，提示条的「去设置」到「AI 功能」，第 23 张工单）；写入口的名字，到「收集」里它那一页 */
export const settingsTab = (name: string, later = false): Page => {
  const tab = tabByName(name, later).name;
  const inner = entranceNamed(name) ?? SPOTS[name];
  return { source: SETTINGS, path: inner ? [tab, inner] : [tab] };
};

/** 并进别的页、又不在那一页最上面的：照旧名字来的滚到它现在的那一组（组的名字是 data-group） */
const SPOTS: Partial<Record<string, string>> = { 本地模型: '本地模型', 本地处理: '处理进度' };

/** 打开以后滚到哪一组；没写是 null（停在最上面） */
export const settingsSpot = (page: Page): string | null =>
  inSettings(page) && !settingsInner(page) ? (page.path[1] ?? SPOTS[page.path[0] ?? ''] ?? null) : null;

/** 地址里写着点进了哪一条入口；没有是 null */
export const settingsInner = (page: Page): Entrance | null => (inSettings(page) ? entranceNamed(page.path[1] ?? page.path[0]) : null);

/** 工具栏的标题：点进了哪一条入口写它的名字，平时写这一页的 */
export const settingsTitle = (page: Page, tab: Tab): string => ENTRANCE_TITLES[settingsInner(page) ?? ''] ?? tab.name;

const entranceNamed = (name: string | undefined): Entrance | null =>
  name === '手机收集' ? 'iPhone' : (ENTRANCES.find((one) => one === name) ?? null);
