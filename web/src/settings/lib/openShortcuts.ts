// 「?」：打开设置的「快捷键」那一页（待定第 40 张），在哪一页按都行；返回时回到原来那里。
import { navGo, SETTINGS } from '../../nav';
import { SHORTCUTS } from './tabs';

export const openShortcuts = () => navGo({ source: SETTINGS, path: [SHORTCUTS] }, { root: true });
