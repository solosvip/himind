// 「约 N 分钟读完」（Reddit 帖子、普通网页的详情）：英文一分钟读 200 个词，中文 400 个字；不到一分钟也写 1 分钟。
const WORDS_PER_MINUTE = 200;
const HAN_PER_MINUTE = 400;

export function readingMinutes(text: string): number {
  const han = text.match(/\p{Script=Han}/gu)?.length ?? 0;
  const words = text.replace(/\p{Script=Han}/gu, ' ').match(/[\p{L}\p{N}]+(?:['’][\p{L}]+)*/gu)?.length ?? 0;
  return Math.max(1, Math.round(words / WORDS_PER_MINUTE + han / HAN_PER_MINUTE));
}
