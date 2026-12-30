// 一份报告能做什么：在访达中显示、删除。名单、侧栏的右键和工具栏的「更多」都用它。正在写的还没有文件，只列删除（后台会说先停下）。
import type { ReportSummary } from '../../bridge';
import type { MenuEntry } from '../../parts';
import type { ReportsData } from './reportsData';

export const reportMenu = ({ id, state }: Pick<ReportSummary, 'id' | 'state'>, data: ReportsData, remove: () => void): MenuEntry[] => [
  ...(state === 'writing' ? [] : [{ label: '在访达中显示', icon: 'folder', onSelect: () => void data.reveal(id) } as const]),
  { label: '删除报告', icon: 'trash', danger: true, onSelect: remove },
];
