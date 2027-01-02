// 原版模块：公众号文章打开以后详情里装原版的框（公众号这条线第 03 张）。对外只有这个入口；
// 框里 himind 自己跑的那一小段（lib/frame.ts）单独打包成 page-frame.js，由外框放进框里，不经这里。
export { ArticlePage } from './lib/ArticlePage';
export type { ArticlePageProps } from './lib/ArticlePage';
// 普通网页的详情也用（web-detail）：问后台存下了什么，正文里的链接点了怎么办，下面「图片文字」那一行
export { articleLinks } from './lib/articleLinks';
export { usePageTexts } from './lib/usePageTexts';
export { useSavedArticle } from './lib/useSavedArticle';
// 普通网页的原版（网页这条线第 03 张）
export { WebLive } from './lib/WebLive';
export type { WebLiveProps } from './lib/WebLive';
export { WebOriginal } from './lib/WebOriginal';
export type { WebOriginalProps } from './lib/WebOriginal';
