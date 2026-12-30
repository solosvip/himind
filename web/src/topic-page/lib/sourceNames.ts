// 左边列着的几条收藏各写什么，叫人认得出是哪一条。平常写作者；没写作者的（自己拖进来的文件、没署名的网页）写标题；
// 同一个作者的几条，名字下面再写一行标题，不然几行一模一样。标题开头一样的，把一样的那截收掉：这一栏窄，后面的字看不到。
import type { SourceItem } from '../../bridge';
import { nameOf } from './From';

export interface SourceName {
  name: string;
  /** 名字下面那一行 */
  title?: string;
}

/** 开头一样的字到了这么多，才值得收 */
const SAME = 6;
/** 收掉的那截留几个字打头：汉字两个，英文四个 */
const headOf = (words: readonly string[]) => (/\w/.test(words[0] ?? '') ? 4 : 2);

/** 几个标题开头一样的，从不一样的地方写起，前面留个头：「手冲笔记合集：三月」「手冲笔记合集：四月」是「手冲…三月」「手冲…四月」 */
export function tellApart(titles: readonly string[]): string[] {
  const words = titles.map((one) => [...one]);
  return words.map((own, i) => {
    let same = 0;
    for (const [j, other] of words.entries()) {
      if (j === i) continue;
      let at = 0;
      while (at < own.length && own[at] === other[at]) at++;
      // 一字不差的分不开，照原样写
      if (at < own.length) same = Math.max(same, at);
    }
    // 英文、数字从一个词的开头写起，不从半截写
    while (same > 0 && /\w/.test(own[same] ?? '') && /\w/.test(own[same - 1]!)) same--;
    return same < SAME ? titles[i]! : `${own.slice(0, headOf(own)).join('')}…${own.slice(same).join('').trimStart()}`;
  });
}

export function sourceNames(items: readonly SourceItem[]): ReadonlyMap<string, SourceName> {
  const times = new Map<string, number>();
  for (const { author } of items) times.set(author, (times.get(author) ?? 0) + 1);
  const titled = items.filter(({ author, title }) => title && (!author || times.get(author)! > 1));
  const cut = tellApart(titled.map((one) => one.title)), titles = new Map(titled.map((one, i) => [one.key, cut[i]!]));
  return new Map(items.map((item) => {
    const title = titles.get(item.key);
    return [item.key, !title ? { name: nameOf(item) } : item.author ? { name: item.author, title } : { name: title }];
  }));
}
