// 标星、选题标成写过了，不等后台回话：手上那一行、那一页先照新的画；没改成再退回去。改成了照旧重要一遍（changeKnowledge 做）。
import type { Entry, EntryRow, Idea, KnowledgeChange, Result } from '../../bridge';
import type { Ask } from './asked';
import type { Listing, Pages } from './entryPages';

export interface Held {
  entry?: Ask<Entry>;
  lists: readonly Pages[];
}

type Mark = Partial<Pick<EntryRow, 'starred' | 'idea'>>;

const listed = (list: Listing, id: string, mark: Mark): Listing => ({
  ...list,
  sections: list.sections.map((section) => ({ ...section, rows: section.rows.map((row) => (row.id === id ? { ...row, ...mark } : row)) })),
});

function draw({ entry, lists }: Held, id: string, mark: Mark): void {
  entry?.patch((value) => ({ ...value, ...mark }));
  for (const pages of lists) pages.patch((list) => listed(list, id, mark));
}

/** 手上这一条现在是什么样：先看它那一页，没开过就看列表里那一行 */
function inHand({ entry, lists }: Held, id: string): Pick<EntryRow, 'starred' | 'idea'> | undefined {
  const page = entry?.get();
  if (page?.phase === 'ready') return page.value;
  for (const pages of lists) {
    const list = pages.get();
    const row = list.phase === 'ready' ? list.value.sections.flatMap((section) => section.rows).find((one) => one.id === id) : undefined;
    if (row) return row;
  }
  return undefined;
}

/** 这一样改动，手上能先画成什么样；不能先画的（改字、移出）回 null。日子照后台的规矩：还是原来那一种的不变。
 *  网址写得不全、写错的先不画，等后台认过：不然先闪一下再换掉 */
export function markOf(change: KnowledgeChange, was: Idea | null, now: Date): Mark | null {
  if (change.op === 'star') return { starred: change.on };
  if (change.op !== 'status' || !was) return null;
  const { state, url: typed } = change;
  const at = state === 'unwritten' ? null : was.state === state ? was.at : now.toISOString();
  const url = state !== 'written' || !typed ? null : /^https?:\/\/[^\s/]+\.\S+$/.test(typed) ? typed : was.url;
  return { idea: { state, at, url, due: was.due, late: null } };
}

export async function atOnce<T>(held: Held, id: string, change: KnowledgeChange, send: () => Promise<Result<T>>): Promise<Result<T>> {
  const was = inHand(held, id);
  const mark = was ? markOf(change, was.idea, new Date()) : null;
  if (!was || !mark) return send();
  draw(held, id, mark);
  const done = await send();
  if (!done.ok) draw(held, id, 'starred' in mark ? { starred: was.starred } : { idea: was.idea });
  return done;
}
