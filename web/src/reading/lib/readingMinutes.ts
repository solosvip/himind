// 「约 N 分钟读完」（Reddit 帖子、普通网页的详情）：英文一分钟读 200 个词，中文 400 个字；不到一分钟也写 1 分钟。
import { wordCount } from '../../shared';

const WORDS_PER_MINUTE = 200;
const HAN_PER_MINUTE = 400;

export function readingMinutes(text: string): number {
  const { han, words } = wordCount(text);
  return Math.max(1, Math.round(words / WORDS_PER_MINUTE + han / HAN_PER_MINUTE));
}
