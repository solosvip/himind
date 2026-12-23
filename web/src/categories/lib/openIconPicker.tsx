// 打开换图标的小面板（parts 的 openPanel），贴着侧栏那一行的「⋯」；挑好就收起
import { openPanel } from '../../parts';
import { IconPicker, type IconPickerProps } from './IconPicker';

export function openIconPicker(anchor: HTMLElement, { category, onPick }: IconPickerProps) {
  openPanel(
    anchor,
    (close) => (
      <IconPicker
        category={category}
        onPick={(icon) => {
          close();
          onPick(icon);
        }}
      />
    ),
    { align: 'start', label: '更换图标' },
  );
}
