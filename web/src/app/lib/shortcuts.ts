// 窗口的快捷键（DESIGN.md「交互」）：和菜单栏里那几项一样，网页先接；没接住的外框菜单栏再接，点了也告诉网页（同一个名字）。每件事是什么键照键表（web/src/shortcuts）。
// 认的是键的位置（code），不认打出来的字：中文输入法、别的键盘布局下 ⌘[ 打出来可能是「【」。
// 撤销（第 15 张工单）、全选（第 16 张）：焦点在输入框里时 useWindowCommands 不接，留给输入框自己撤、全选打的字；
// 在此页中搜索、搜索全部内容（第 18 张）、查找或执行操作（第 19 张）：焦点在输入框里也接（和访达一样）。
import type { Command } from '../../bridge';
import { ADVANCED_KEY, comboOf, windowActionFor, type KeyPress } from '../../shortcuts';

export function commandFor(event: KeyPress): Command | null {
  const combo = comboOf(event);
  if (!combo) return null;
  return combo === ADVANCED_KEY ? 'openAdvanced' : windowActionFor(combo);
}
