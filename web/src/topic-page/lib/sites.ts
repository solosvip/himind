// 查证翻过的网页归成几处：同一页的、名字一样的算一处，分「原始出处」和「第三方」。
// 左边的来源、那束线、依据里的「查证」都照这里认；以前查的没记名字和哪种，照网站合成一处。用到的句子多的排前面。
import type { Check } from '../../bridge';

export type SiteRole = NonNullable<Check['role']>;

export interface Site {
  key: string;
  name: string;
  role: SiteRole | null;
  /** 翻过这一处的哪几页，照先后 */
  urls: readonly string[];
}

export const ROLE_WORDS: Record<SiteRole, string> = { origin: '原始出处', third: '第三方' };

export const host = (url: string) => url.replace(/^https?:\/\/(www\.)?/, '').split('/')[0]!;

/** 名字后面括号里的是说明（「测的是原版」），旁边的依据里写着，这里只列名字 */
const titled = (name: string) => name.replace(/\s*[（(][^（）()]*[）)]?$/, '') || name;

/** 是不是同一页：开头的 www、末尾的斜杠、# 后面那截不算 */
const page = (url: string) => url.toLowerCase().replace(/^https?:\/\/(www\.)?/, '').replace(/#.*$/, '').replace(/\/+$/, '');

/** 查证过的一句：树上的说法，或者收藏里的一句话 */
export interface Checked {
  id: string;
  checked: readonly Check[];
}

export interface Sites {
  all: readonly Site[];
  /** 一句说法翻过哪几处（Site.key） */
  of(claim: Pick<Checked, 'id'> | undefined): readonly string[];
}

export function sitesOf(claims: readonly Checked[]): Sites {
  const found: { key: string; name: string; role: SiteRole | null; urls: string[] }[] = [];
  const at = new Map<string, (typeof found)[number]>();
  const byClaim = new Map<string, string[]>();
  for (const claim of claims) {
    const keys = new Set<string>();
    for (const { url, name, role } of claim.checked) {
      const called = name === null ? host(url) : titled(name), named = `${role ?? ''} ${called}`;
      let site = (role && at.get(page(url))) || at.get(named);
      if (!site) {
        site = { key: `site-${found.length + 1}`, name: called, role, urls: [] };
        found.push(site);
      }
      if (role) at.set(page(url), site);
      at.set(named, site);
      if (!site.urls.includes(url)) site.urls.push(url);
      keys.add(site.key);
    }
    byClaim.set(claim.id, [...new Set([...(byClaim.get(claim.id) ?? []), ...keys])]);
  }
  const uses = new Map<string, number>();
  for (const key of [...byClaim.values()].flat()) uses.set(key, (uses.get(key) ?? 0) + 1);
  const all = found.toSorted((a, b) => uses.get(b.key)! - uses.get(a.key)!);
  return { all, of: (claim) => (claim && byClaim.get(claim.id)) || [] };
}
