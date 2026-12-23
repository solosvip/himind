// 打开看和改分类说明的小面板（parts 的 openPanel），贴着侧栏那一行
import { openPanel } from '../../parts';
import { NotePanel, type NotePanelProps } from './NotePanel';

export function openNotePanel(anchor: HTMLElement, props: NotePanelProps) {
  openPanel(anchor, (close) => <NotePanel {...props} close={close} />, { align: 'start', label: '分类说明' });
}
