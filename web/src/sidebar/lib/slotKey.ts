// ⌘1–9 按侧栏从上到下切（DESIGN.md「交互」）：按的是第几个。认键的位置（code），不认打出来的字（中文输入法下也认）。
import { comboOf } from '../../shortcuts';

type Keys = Pick<KeyboardEvent, 'code' | 'metaKey' | 'altKey' | 'shiftKey' | 'ctrlKey'>;

/** ⌘ 加 1–9 回 1–9，别的回 null */
export function slotFor(event: Keys): number | null {
  const match = /^cmd\+Digit([1-9])$/.exec(comboOf(event) ?? '');
  return match ? Number(match[1]) : null;
}
