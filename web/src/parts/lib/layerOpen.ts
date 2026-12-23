// 公用零件那一层有没有东西开着：菜单、确认框、搜索面板和 ⌘K、弹出窗口（悬停说明、提示条不算）。
// 开着时窗口那一级的手势不接，比如两指横划不算返回（免得在菜单里划着划着页面换了）。
import { confirmStore } from './confirm/confirmStore';
import { floatStore } from './float/floatStore';
import { paletteShown } from './palette/paletteOpen';
import { sheetShown } from './sheet/sheetOpen';

export const layerOpen = () => floatStore.snapshot().open !== null || confirmStore.snapshot().open !== null || paletteShown() || sheetShown();
