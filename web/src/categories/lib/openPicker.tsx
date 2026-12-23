// 打开「放进分类」的小面板（parts 的 openPanel），贴着 anchor（行上、详情工具栏的标签按钮；按 T 时是那一行的标签按钮）
import { openPanel } from '../../parts';
import { CategoryPicker, type PickerProps } from './CategoryPicker';

export function openCategoryPicker(anchor: HTMLElement, props: PickerProps) {
  openPanel(anchor, () => <CategoryPicker {...props} />, { align: 'start', label: '放进分类' });
}
