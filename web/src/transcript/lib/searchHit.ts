// 从关键词搜索的结果点开详情（待定第 44 张第二块）：哪个视频的文字稿里有搜到的词——时间线、整理稿、翻好的都算。
// 有的那张卡片自己展开，里面的词才看得见、才标黄（标黄本身是 search 模块的 useDetailHits 在整个详情里画的）。
import type { Transcript } from '../../bridge';
import { markParts } from '../../shared';

export function transcriptHas(transcript: Transcript | null, words: readonly string[]): boolean {
  if (transcript?.state !== 'done' || !words.length) return false;
  const texts = [...transcript.segments.map((one) => one.text), transcript.tidied ?? '', ...(transcript.translation?.segments ?? []), transcript.translation?.tidied ?? ''];
  return texts.some((text) => markParts(text, words).some((part) => part.hit));
}
