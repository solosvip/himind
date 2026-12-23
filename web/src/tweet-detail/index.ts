// 推文详情模块。对外只有这一个入口。
export { TweetDetail } from './lib/TweetDetail';
// 推文和 Reddit 帖子的详情共用的那一层，和 Reddit 详情也要的「翻译」那一行（Reddit这条线第 02 张）
export { usePostFrame } from './lib/postFrame';
export type { PostFrame } from './lib/postFrame';
export { TranslateLine } from './lib/TranslateLine';
export { useTranslating } from './lib/useTranslate';
// 只要翻译这一样的（普通网页的正文，网页这条线第 06 张）
export { useRootTranslation } from './lib/useRootTranslation';
export { PostMedia } from './lib/PostMedia';
export { CommentsSection, DeleteOne, useCommentDelete } from './lib/commentDelete';
export type { CommentDelete } from './lib/commentDelete';
export { PostRow, SelfBadge } from './lib/PostRow';
export { CountsLine } from './lib/CountsLine';
export { postFromItem } from './lib/postFromItem';
