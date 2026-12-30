// 知识库的数据：要来、存着、变了再要。对外只有这一个入口。
export type { Asked } from './lib/asked';
export type { Listing, Pages, Section } from './lib/entryPages';
export { jobsOf, useGrown, useJobs } from './lib/useExtract';
export { useFind } from './lib/useFind';
export { homeOf } from './lib/homeOf';
export { gotText, GROWS, labelOf, OFF_TREE, SAYING, thingOf } from './lib/labelOf';
export { branchChoices, pathText, useTopicChoices, type Choice } from './lib/homes';
export { useRecent, useWaiting, waitingCount } from './lib/useRecords';
export { changeKnowledge, knownName, neighbours, useKbCount, useOriginal, useTopic, useTopicIf, useTree, useBranch } from './lib/useKnowledge';
export { useDirections, useEntry, useEntryDirection, useEntryList } from './lib/useKnowledge';
