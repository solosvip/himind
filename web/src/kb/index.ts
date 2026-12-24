// 旧的知识库数据（第 1 段第 34 张工单，接的是假外框编的内容）：只剩「进知识库」那个小窗和收藏详情上那颗按钮在用
// （useKb 整扇窗口一份；useKbEntry 打开的一条的正文；KbEntryView 小窗第 3 步的预览；goEntry 去知识库）。
// 小窗换成新的以后整个删掉（.scratch/知识库/issues/04）。对外只有这一个入口。
export { entryById, useKb, useKbEntry } from './lib/kbStore';
export type { EntryState, KbStore } from './lib/kbStore';
export { typeIcon } from './lib/typeIcon';
export { goEntry } from './lib/goEntry';
export { KbEntryView } from './lib/KbEntryView';
export type { KbEntryViewProps } from './lib/KbEntryView';
