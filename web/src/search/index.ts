// 关键词搜索（第 1 段第 18 张工单，DESIGN.md「交互」搜索）：写条件的弹出面板（SearchPanel，openSearch 打开）、侧栏最上面的「搜索全部内容」（SearchEntry）、
// 结果页的条件（写进地址 writeQuery、读回来 readQuery、交给后台的 searchFilter、标题 searchTitle）、结果最上面对得上的作者（SearchAuthors）。
// 结果页本身是列表模块照条件要的（按保存时间排、搜到的词标黄）；从结果点开的详情里搜到的词标黄、滚到第一处（useDetailHits）。对外只有这一个入口。
export { SearchPanel } from './lib/SearchPanel';
export type { SearchPanelProps } from './lib/SearchPanel';
export { SearchEntry } from './lib/SearchEntry';
export { SearchAuthors } from './lib/SearchAuthors';
export { closeSearch, openSearch } from './lib/panelStore';
export { BLANK, queryHere } from './lib/panel';
export type { PanelData, PanelNames, PanelQuery, PanelSource } from './lib/panel';
export { isSentence, NO_QUERY, readQuery, searchFilter, searchTitle, searchWords, TIMES, WHAT_WIRE, writeQuery } from './lib/query';
export type { SearchQuery, TimeName } from './lib/query';
export { useDetailHits } from './lib/detailHits';
