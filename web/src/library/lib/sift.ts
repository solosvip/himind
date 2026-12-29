// 照挑的、找的把要来的那些筛一遍（后台不管筛：筛的时候页面把这一个方向全要来）。
import type { EntryRow, EntryUse } from '../../bridge';
import { ALL, type Filter } from './filter';

/** 正在挑、正在找：要全部要来才查得到 */
export const sifting = ({ only, q, starred }: Filter): boolean => only !== ALL || starred || q.trim() !== '';

export function sift(rows: readonly EntryRow[], use: EntryUse, { only, q, starred }: Filter): readonly EntryRow[] {
  if (use === 'pick') return starred ? rows.filter((row) => row.starred) : rows;
  if (use !== 'look') return rows;
  const want = q.trim().toLowerCase();
  if (only === ALL && !want) return rows;
  return rows.flatMap((row) => {
    // 找的字在题目、作者上，这一组的每一句都留着
    const whole = !want || `${row.title}\n${row.item.author}`.toLowerCase().includes(want);
    const claims = (row.claims ?? []).filter((one) => (only === ALL || one.kind === only) && (whole || one.text.toLowerCase().includes(want)));
    return claims.length ? [{ ...row, claims }] : [];
  });
}
