// 知识库模块（第 1 段第 34 张工单，照新原型 知识库.js）：知识库的数据（useKb，整扇窗口一份；useKbEntry 打开的一条的正文）、
// 一页列哪些条目（entriesOf）、条目类型的图标（typeIcon）、条目列表（KbRows）、一条的样子（KbEntryView，进知识库的预览也用它）。
// 知识库藏着（Shell.later 是 false 时什么都不要、不画），第 4 段接数据时露出来。对外只有这一个入口。
export { entryById, useKb, useKbEntry } from './lib/kbStore';
export type { EntryState, KbStore } from './lib/kbStore';
export { entriesOf, typeIcon } from './lib/kbList';
export { goEntry } from './lib/goEntry';
export { KbRows } from './lib/KbRows';
export type { KbRowsProps } from './lib/KbRows';
export { KbEntryView } from './lib/KbEntryView';
export type { KbEntryViewProps } from './lib/KbEntryView';
