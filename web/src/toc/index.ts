// 长文的目录（第 1 段第 33 张工单，照新原型 目录.js）：MD 文件的阅读页在用，以后知识库的条目也用。
// TocLayout 包住正文那一栏（正文那一块加 className="toc-main"，节的元素 id 是「sec-」加目录项的编号）；
// TocButton 放在详情的工具栏上；jumpToSection 给正文里「#某一节」的链接用。
export { TocButton } from './lib/TocButton';
export { TocLayout } from './lib/TocLayout';
export type { TocLayoutProps } from './lib/TocLayout';
export type { TocItem } from './lib/tocStore';
export { jumpToSection } from './lib/tocStore';
