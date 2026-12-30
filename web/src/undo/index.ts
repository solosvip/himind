// 撤销记录（第 1 段第 15 张工单）：⌘Z 和提示条上的「撤销」用的同一份，只管这次打开窗口以来的。对外只有这一个入口。
export { nameOf } from './lib/nameOf';
export { dropUndo, forgetUndo, MAX_UNDO, recordUndo, subscribeUndone, undoCount, undoEntry, undoFromToast, undoLatest } from './lib/undoStack';
export type { UndoEntry, UndoOutcome } from './lib/undoStack';
