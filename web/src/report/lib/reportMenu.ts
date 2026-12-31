// 一份报告能做什么：重命名、在访达中显示、移到废纸篓。名单、侧栏的右键和工具栏的「更多」都用它。正在写的还没有文件，不列「在访达中显示」（移走时后台会说先停下）。
import { MAX_REPORT_TITLE, type ReportSummary } from '../../bridge';
import { openNamePanel, type MenuEntry } from '../../parts';
import type { ReportsData } from './reportsData';

export interface ReportMenuRun {
  /** 改名的小面板贴着谁 */
  at: HTMLElement;
  align?: 'start' | 'end';
  remove(): void;
}

export function reportMenu(one: Pick<ReportSummary, 'id' | 'state' | 'title'>, data: ReportsData, { at, align, remove }: ReportMenuRun): MenuEntry[] {
  const rename = (draft?: string) => at.isConnected && openNamePanel(at, {
    title: '重命名', name: one.title, draft, label: `「${one.title}」的新名称`, longest: MAX_REPORT_TITLE, align,
    onSave: (title, left) => data.rename(one, title, left ? () => rename(title) : undefined),
  });
  return [
    { label: '重命名', icon: 'pencil', onSelect: () => void rename() },
    ...(one.state === 'writing' ? [] : [{ label: '在访达中显示', icon: 'folder', onSelect: () => void data.reveal(one.id) } as const]),
    { label: '移到废纸篓', icon: 'trash', danger: true, onSelect: remove },
  ];
}
