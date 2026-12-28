// 换一步前后，页上的这一样是原来的哪一样。一段话会多一句、一张表会多一行，第几块、第几行都对不上：照写着什么字、挂着哪几句说法认。

export interface Thing {
  /** 哪一类：在哪一节、是段落还是一行、一格。只在同一类里认 */
  sort: string;
  text: string;
  /** 挂着哪几句说法 */
  claims: ReadonlySet<string>;
}

/** after 里每一样是 before 里的第几样，新来的是 null。先认字一样的，再认有同一句说法的；都没挂说法、只剩一个对一个的也算 */
export function matched(before: readonly Thing[], after: readonly Thing[]): (number | null)[] {
  const left = new Map<string, number[]>();
  before.forEach((one, i) => left.set(one.sort, [...(left.get(one.sort) ?? []), i]));
  const found = after.map((): number | null => null);
  const pass = (same: (was: Thing, now: Thing, rest: readonly number[]) => boolean) =>
    after.forEach((now, i) => {
      const rest = found[i] === null ? left.get(now.sort) : undefined;
      const at = rest?.findIndex((one) => same(before[one]!, now, rest)) ?? -1;
      if (at >= 0) found[i] = rest!.splice(at, 1)[0]!;
    });
  pass((was, now) => was.text === now.text);
  pass((was, now) => [...now.claims].some((id) => was.claims.has(id)));
  const many = new Map<string, number>();
  after.forEach((now, i) => found[i] === null && many.set(now.sort, (many.get(now.sort) ?? 0) + 1));
  pass((was, now, rest) => rest.length === 1 && many.get(now.sort) === 1 && !was.claims.size && !now.claims.size);
  return found;
}
