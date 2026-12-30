// MD 排成阅读页（第 1 段第 33 张工单，照新原型 MD排版.js）：照 Obsidian 的写法认一篇 MD（parseMarkdown，只出数据），
// 再排成元素（MarkdownBody，链接点了做什么由用的人给）。文件的详情用它；以后知识库的条目也用它。
export { cells as tableCells, isTable, parseBlocks } from './lib/blocks';
export type { Block as MdBlock } from './lib/blocks';
export { BARE_URL } from './lib/inline';
export { findHead, headIndex, mdSummary, parseMarkdown, TITLE_ID } from './lib/document';
export type { MdDoc, TocEntry } from './lib/document';
export { MarkdownBody, sectionDomId } from './lib/MarkdownBody';
export type { MarkdownBodyProps, MarkdownLinks } from './lib/MarkdownBody';
