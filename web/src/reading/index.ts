// 读的那一页共用的零件：开头那两行（Reddit 帖子、普通网页的详情）、约几分钟读完、那一页的留白（reading.css）。对外只有这一个入口。
export { ReadingHead } from './lib/ReadingHead';
export type { ReadingHeadProps } from './lib/ReadingHead';
export { readingMinutes } from './lib/readingMinutes';
