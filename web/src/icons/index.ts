// 图标模块对外只有这一个入口：<Icon name="star" size="md" />，和全部图标的名字（设计规范页列全貌用）。
// 形状是 SF Symbols 原样导出的（工具/导出图标.swift 生成 lib/symbols.ts），平台标志是手画的。
export { Icon, iconNames } from './lib/Icon';
export type { CategoryIconName, IconName, IconSize } from './lib/Icon';
export { categoryIconList } from './lib/categoryIconList';
export { directionIcon } from './lib/directionIcon';
export { iconMarkup } from './lib/markup';
