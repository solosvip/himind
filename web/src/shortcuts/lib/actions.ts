// 有哪些操作能用快捷键、默认是什么键、在设置里归哪一组。加一个操作＝在这里加一行。
import type { Combo } from './combo';

export type Group = '浏览' | '整理' | '搜索' | '窗口';
export const GROUPS: readonly Group[] = ['浏览', '整理', '搜索', '窗口'];

export interface Action {
  id: string;
  name: string;
  group: Group;
  combo: Combo;
  /** 在哪儿认：window 是菜单栏里的那些，在输入框里打字时也认（键里要有 ⌘ 或 ⌃，不然打字时会误触）；list 在列表和详情里认，打字时不认 */
  scope: 'list' | 'window';
}

export const ACTIONS = [
  { id: 'prev', name: '上一条', group: '浏览', combo: 'KeyK', scope: 'list' },
  { id: 'next', name: '下一条', group: '浏览', combo: 'KeyJ', scope: 'list' },
  { id: 'toggle', name: '打开或关闭详情', group: '浏览', combo: 'Space', scope: 'list' },
  { id: 'open', name: '打开所选内容', group: '浏览', combo: 'Enter', scope: 'list' },
  { id: 'original', name: '在浏览器中打开原帖', group: '浏览', combo: 'KeyO', scope: 'list' },
  { id: 'star', name: '标星或取消标星', group: '整理', combo: 'KeyS', scope: 'list' },
  { id: 'read', name: '标为已读或未读', group: '整理', combo: 'KeyU', scope: 'list' },
  { id: 'file', name: '放进分类', group: '整理', combo: 'KeyT', scope: 'list' },
  { id: 'kb', name: '存到知识库', group: '整理', combo: 'KeyL', scope: 'list' },
  { id: 'copy', name: '复制路径给 AI', group: '整理', combo: 'cmd+KeyC', scope: 'list' },
  { id: 'trash', name: '移到废纸篓', group: '整理', combo: 'cmd+Backspace', scope: 'list' },
  { id: 'selectAll', name: '全选', group: '整理', combo: 'cmd+KeyA', scope: 'window' },
  { id: 'undo', name: '撤销', group: '整理', combo: 'cmd+KeyZ', scope: 'window' },
  { id: 'find', name: '在此页中搜索', group: '搜索', combo: 'cmd+KeyF', scope: 'window' },
  { id: 'findAll', name: '搜索全部内容', group: '搜索', combo: 'shift+cmd+KeyF', scope: 'window' },
  { id: 'commandPalette', name: '查找或执行操作', group: '搜索', combo: 'cmd+KeyK', scope: 'window' },
  { id: 'toggleSidebar', name: '显示或隐藏侧栏', group: '窗口', combo: 'alt+cmd+KeyS', scope: 'window' },
  { id: 'toggleFull', name: '铺满窗口阅读', group: '窗口', combo: 'shift+cmd+Enter', scope: 'window' },
  { id: 'back', name: '返回', group: '窗口', combo: 'cmd+BracketLeft', scope: 'window' },
  { id: 'forward', name: '前进', group: '窗口', combo: 'cmd+BracketRight', scope: 'window' },
  { id: 'openSettings', name: '打开设置', group: '窗口', combo: 'cmd+Comma', scope: 'window' },
  { id: 'help', name: '查看快捷键', group: '窗口', combo: 'shift+Slash', scope: 'list' },
] as const satisfies readonly Action[];

/** 「高级设置」平常藏着，键是固定的：露在能改的里面就等于把它说出来了（待定第 37 张） */
export const ADVANCED_KEY: Combo = 'alt+cmd+Comma';

export type ActionId = (typeof ACTIONS)[number]['id'];
export type ListAction = Extract<(typeof ACTIONS)[number], { scope: 'list' }>['id'];
export type WindowAction = Extract<(typeof ACTIONS)[number], { scope: 'window' }>['id'];
/** 这扇窗口里有的操作：知识库藏着时（later 是 false）没有「存到知识库」 */
export const actionsIn = (later: boolean): readonly (Action & { id: ActionId })[] => ACTIONS.filter((one) => later || one.id !== 'kb');
export const actionById = (id: ActionId): Action => ACTIONS.find((one) => one.id === id)!;
