// 还没打字时列几句能说的（纯函数）：照他正看着什么给，点一下就交给助手。停在「尚未归类」那一页的，能整批归。没开着什么的不列，框里那句灰字已经说了能做什么。
import type { AssistantPlace } from '../../bridge';

export function hintsFor({ quote, passage, picked, item, topic, claim, prompt, report }: AssistantPlace, unsorted = false): string[] {
  // 选中的是报告里的一段：能照着改
  if (passage) return ['这里再细一点', '请核对这一段的原文', '改得简短一些'];
  if (quote) return ['这段话是什么意思', '还有哪几条讲到这个'];
  if (picked && picked.length > 1) return ['这几条各讲了什么', '这几条的说法有什么不同', '给这几条放进合适的分类'];
  if (item !== undefined) return ['这条讲了什么', '还有哪几条讲同一件事'];
  if (claim !== undefined) return ['请核对这一句的原文', '还有哪几条讲到这个'];
  if (topic !== undefined) return ['这里最要紧的是哪几句', '有没有互相矛盾的说法'];
  if (report !== undefined) return ['用三句话概括这份报告', '还有哪几条讲到这件事'];
  if (prompt !== undefined) return ['这条提示词适合用来做什么', '还有哪几条提示词和它相近'];
  return unsorted ? ['把没分类的归一下', '看看已经分好的有没有放错'] : [];
}
