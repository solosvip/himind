// 标星不等后台回话：手上那一行、那一页先照新的画；没改成再退回去。改成了照旧重要一遍（changeKnowledge 做）。
import type { Entry, Result } from '../../bridge';
import type { Ask } from './asked';
import type { Listing, Pages } from './entryPages';

export interface Held {
  entry?: Ask<Entry>;
  lists: readonly Pages[];
}

const listed = (list: Listing, id: string, on: boolean): Listing => ({
  ...list,
  sections: list.sections.map((section) => ({ ...section, rows: section.rows.map((row) => (row.id === id ? { ...row, starred: on } : row)) })),
});

function inHand({ entry, lists }: Held, id: string, on: boolean): void {
  entry?.patch((value) => ({ ...value, starred: on }));
  for (const pages of lists) pages.patch((list) => listed(list, id, on));
}

export async function starAtOnce<T>(held: Held, id: string, on: boolean, send: () => Promise<Result<T>>): Promise<Result<T>> {
  inHand(held, id, on);
  const done = await send();
  if (!done.ok) inHand(held, id, !on);
  return done;
}
