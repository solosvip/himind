// 知识树那一页。对外只有这一个入口。
export { AskBox, focusAsk, justAsked, type AskBoxProps } from './lib/AskBox';
export { useAskPlace } from './lib/askPlace';
export { firstWords, type FirstFacts, type FirstGo } from './lib/firstSteps';
export { FirstTree } from './lib/FirstTree';
export { KnowledgeTreeView } from './lib/KnowledgeTreeView';
export { LimbView } from './lib/LimbView';
// 主题页也画线、也量窗口
export { inks, useSize } from './lib/view';
// 知识库的列表和条目页：线和叶子照同一套分法分新旧
export { leafTier } from './lib/picture';
export { sinceOf } from './lib/view';
export type { KnowledgeTreeViewProps, RecentFocus } from './lib/KnowledgeTreeView';
// 从右边那一栏往树上引的线：画在同一种画布上，跟树上的线走同一个时钟
export { useOverlay, type Overlay } from './lib/overlay';
export { playedSince, ramp } from './lib/play';
export type { Target } from './lib/plan';
