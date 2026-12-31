// 助手改过的（助手第 07、08 张）：一批改动自己的那一页（四格、点名改的）、右边每类几条、工具栏上换着看哪一格，指着几处写的标注（notes），和改过几批的名单、它们列在一起的那一页（EditList）；
// 每日检查那张单子（checkFeed、CheckPane、CheckTools）；
// 走到主题页上看的那一处（walkTo、useEdited）：改了哪几个字、旁边那张小卡。对外只有这一个入口。
export { EditPage } from './lib/EditPage';
export type { EditPageProps } from './lib/props';
export { EditTools } from './lib/EditTools';
export { ShelfChart } from './lib/ShelfChart';
export { editFeed, type EditFeed } from './lib/editFeed';
export { stepIn } from './lib/stepIn';
export { EditList } from './lib/EditList';
export { DOING, nameOf } from './lib/batchText';
export { useEdits } from './lib/editsData';
export { checkFeed, useCheck, type CheckFeed } from './lib/checkFeed';
export { CheckPane } from './lib/CheckPane';
export { CheckTools } from './lib/CheckTools';
export { useNotes } from './lib/notes';
export { useEdited } from './lib/useEdited';
export { leaveWalked, useWalked, walkTo } from './lib/walked';
