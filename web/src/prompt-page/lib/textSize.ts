// 一条提示词一共多少字，写成「139 字」「1.1 万字」。
import { countText, wordCount } from '../../shared';

export function textSize(text: string): string {
  const { han, words } = wordCount(text), count = han + words;
  return `${countText(count, ' ')}${count < 10_000 ? ' ' : ''}字`;
}
