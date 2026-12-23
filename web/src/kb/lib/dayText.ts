// 知识库的日子（后台给「2026-10-17」，按天）写成和别处一样的「10月17日」（不是今年的带年份）
import { dateText } from '../../shared';

export function dayText(day: string, now: Date): string {
  const [y, m, d] = day.split('-').map(Number);
  return dateText(new Date(y!, (m ?? 1) - 1, d ?? 1), now);
}
