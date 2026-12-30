// 关键词搜索（第 1 段第 18 张工单，DESIGN.md「交互」搜索）：能放哪些条件、怎么放（conditions，底下那个框照它画），
// 结果页的条件（写进地址 writeQuery、读回来 readQuery、交给后台的 searchFilter、标题 searchTitle）、结果最上面对得上的作者（SearchAuthors）、
// 结果页工具栏上换着搜文字、图片、视频的按钮（MeaningTool，打开了语义搜索时有）。
// 结果页本身是列表模块照条件要的（按保存时间排、搜到的词标黄）；从结果点开的详情里搜到的词标黄、滚到第一处（useDetailHits）。对外只有这一个入口。
export { SearchAuthors } from './lib/SearchAuthors';
export {
  addable, BLANK, choose, dropLast, KIND_NAME, placeholder, prefixKind, queryHere, remove, resultSource, suggest, suggestionName,
} from './lib/conditions';
export type { Conditions, Kind, PickData, PickNames, PickSource, Suggestion } from './lib/conditions';
export { MeaningTool, type MeaningToolProps } from './lib/MeaningTool';
export { hasCondition, isSentence, NO_QUERY, readQuery, searchFilter, searchTitle, searchWords, TIMES, WHAT_WIRE, writeQuery } from './lib/query';
export type { SearchQuery, TimeName } from './lib/query';
export { useDetailHits } from './lib/detailHits';
