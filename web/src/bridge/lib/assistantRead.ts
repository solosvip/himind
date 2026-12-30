// 读助手、报告的回话都用的几样：一串里每个都要读得懂、有字的才算、认得的那几种。

/** 一串里每个都读得懂才算；读不懂回 null */
export function every<T>(raw: unknown, read: (one: unknown) => T | null): T[] | null {
  if (!Array.isArray(raw)) return null;
  const all = raw.map(read);
  return all.every((one) => one !== null) ? (all as T[]) : null;
}

export const words = (value: unknown) => (typeof value === 'string' && value ? value : null);
export const known = <T extends string>(names: readonly T[], value: unknown) => names.find((one) => one === value) ?? null;
