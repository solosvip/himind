// 助手（.scratch/助手）：底下浮着的那个框，哪一页都有（AskBar）；叫开它放好哪些条件（openBar）；⌘J 跟助手说（toggleAsk）；Esc 先收展开着的（foldOpen）；
// 一起整理几条收藏（openKeep）；页面说框停在哪（useBarSeat）、先让开（useBarYield）。对外只有这一个入口。
export { AskBar, type AskBarProps, type BarGo } from './lib/AskBar';
export { foldOpen, openBar, openKeep, toggleAsk } from './lib/bar';
export { useBarSeat, useBarYield } from './lib/seat';
