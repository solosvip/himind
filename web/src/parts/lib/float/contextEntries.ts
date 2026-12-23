// 右键时里面的零件给这一次右键加几项（待定第 48 张）：详情里图上的「看大图」「存原尺寸图片」、视频上的「下载视频」。
// 零件在自己的 onContextMenu 里 addContextEntries 加上，事件往外冒到接右键的那一层（详情），它用 contextEntries 取出来放在菜单最前面。
// 按这一次右键事件记、不记在页面上：下一次右键自然是空的；套着几层的，里面那层加的排在前面。
import type { MenuEntry } from './menuModel';

/** React 的右键事件（只用到它包着的那个浏览器事件） */
type ContextEvent = { nativeEvent: Event };

const added = new WeakMap<Event, MenuEntry[]>();

export function addContextEntries(event: ContextEvent, entries: readonly MenuEntry[]) {
  if (entries.length === 0) return;
  added.set(event.nativeEvent, [...(added.get(event.nativeEvent) ?? []), ...entries]);
}

export const contextEntries = (event: ContextEvent): readonly MenuEntry[] => added.get(event.nativeEvent) ?? [];
