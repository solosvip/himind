// ⌘K 模块（第 1 段第 19 张工单）：一个框找到作者、分类、内容，也能直接做事。对外只有这一个入口。
export { CommandPalette } from './lib/CommandPalette';
export type { CommandPaletteProps } from './lib/CommandPalette';
export { closeCommandPalette, openCommandPalette } from './lib/paletteStore';
export type { Act, ItemAct, PaletteData } from './lib/results';
