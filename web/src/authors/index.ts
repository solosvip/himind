// 作者（第 1 段第 14 张工单，CONTEXT.md「作者」）：按账号认人，改了名的还是同一个。对外只有这一个入口。
// 一个来源的全部作者和置顶（useAuthors）、作者页的资料卡（useProfile、AuthorProfile）、作者目录和工具栏上它的排法（AuthorDirectory、DirectorySortControl）、
// 侧栏列哪些（pinnedAuthors）、几个来源的作者合在一起（useEveryAuthor，全部来源一起搜时用）。作者页的列表是列表模块按作者要的（按发布时间排）。
export { AuthorDirectory } from './lib/AuthorDirectory';
export type { AuthorDirectoryProps } from './lib/AuthorDirectory';
export { AuthorProfile } from './lib/AuthorProfile';
export type { AuthorProfileProps } from './lib/AuthorProfile';
export { DirectorySortControl } from './lib/directorySort';
export { matches as authorMatches, pinnedAuthors } from './lib/arrange';
export { useAuthors, useProfile } from './lib/useAuthors';
export type { Authors } from './lib/useAuthors';
export { useEveryAuthor } from './lib/useEveryAuthor';
export type { SourcedAuthor } from './lib/useEveryAuthor';
