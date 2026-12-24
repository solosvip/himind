// 一长列东西一截一截要（待归类、最近更新）：先要头一截，看完了再要下一截；知识库变了，照原来看到哪重要一遍。
import type { Result, Shell } from '../../bridge';
import { createAsk, type Ask } from './asked';

interface Slice {
  total: number;
  rows: readonly { id: string }[];
}

export interface Feed<T extends Slice> extends Ask<T> {
  /** 接着要下一截 */
  more(): void;
}

export function createFeed<T extends Slice>(shell: Pick<Shell, 'subscribe'>, fetch: (offset: number) => Promise<Result<T>>): Feed<T> {
  /** 至少要到这么多条 */
  let want = 1;
  const ask = createAsk<T>(shell, async () => {
    const first = await fetch(0);
    if (!first.ok) return first;
    let rows: T['rows'] = first.value.rows;
    while (rows.length < Math.min(want, first.value.total)) {
      const next = await fetch(rows.length);
      if (!next.ok) return next;
      // 中间有新的排到前头，前一截末尾那几条会再来一回，只留一份
      const have = new Set(rows.map((row) => row.id));
      const fresh = next.value.rows.filter((row) => !have.has(row.id));
      if (!fresh.length) break;
      rows = [...rows, ...fresh];
    }
    return { ok: true, value: { ...first.value, rows } };
  });
  return {
    ...ask,
    more() {
      const held = ask.get();
      if (held.phase !== 'ready' || held.value.rows.length >= held.value.total || want > held.value.rows.length) return;
      want = held.value.rows.length + 1;
      ask.again();
    },
  };
}
