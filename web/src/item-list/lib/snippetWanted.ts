// 搜索结果里那一行要不要露出「搜到的那句」（待定第 44 张，2026-11-28 用户定）：后台给了那句（Item.snippet），
// 而行上看得见的字里没有搜到的词时才露。这里照字估（列表画出来以前估行高用）：推文那一行看得见名字、最要紧的那句、接着的话的前几行，
// 文章那一行看得见作者名、标题、摘要的前几行。真画出来以后 SearchSnippet.tsx 的 useSnippet 照搜到的词有没有被收起来的那几行挡住再定一次。
import type { Item } from '../../bridge';
import { markParts } from '../../shared';
import { listFacts } from './listFacts';
import { gistOf } from './rowGist';

export function snippetWanted(item: Item, marks: readonly string[] | undefined, visible: readonly string[]): boolean {
  if (!marks?.length || !item.snippet) return false;
  if (visible.some((text) => markParts(text, marks).some((part) => part.hit))) return false;
  // 打的是一句话时没有词可标黄（搜索第 10 张）：那句整个都在行上看得见，就不再露一遍
  return !plain(visible.join('')).includes(plain(item.snippet));
}

/** 只比字：行上换行处会补逗号、去掉表情和项目符号（tweet 的 gist.ts），标点对不上 */
const plain = (text: string) => text.replace(/[^\p{L}\p{N}]+/gu, '');

/** 一行约三十二个字：那句最多两行，接着的话最多三行、有图两行，前面这么多字大概看得见 */
const SEEN = { two: 60, three: 90 };

/** 推文那一行看得见的字：名字、@账号（搜到它时补出来）、最要紧的那句、接着的话的前几行、第一个网址 */
export function tweetVisible(item: Item): string[] {
  const { lead, rest, links } = gistOf(item);
  return [item.authorName, item.authorHandle, lead.slice(0, SEEN.two), rest.slice(0, item.media.length > 0 ? SEEN.two : SEEN.three), links[0] ?? ''];
}

/** 文章那一行看得见的字：名字、标题、摘要的前几行 */
export function articleVisible(item: Item): string[] {
  const { title, summary, media } = listFacts(item);
  return [item.authorName, title.slice(0, SEEN.two), summary.slice(0, media.length > 0 ? SEEN.two : SEEN.three)];
}

/** 画出来以后量：搜到的词有没有一处看得见——不在 .item-row-snippet 里，也没被收行（overflow 不是 visible 的上一层）挡在外面。
 * 行上一处标黄的都没有（只在行上看不到的字里，或者打的是一句话）：没有收着的行、那句的字又都在上面，算看得见；说不准的回 null，照字估的 */
export function hitSeen(body: HTMLElement, snippet: string): boolean | null {
  const marks = [...body.querySelectorAll('mark')].filter((mark) => !mark.closest('.item-row-snippet'));
  if (marks.length === 0) {
    if ([...body.querySelectorAll('*')].some((one) => getComputedStyle(one).overflow !== 'visible' && one.scrollHeight > one.clientHeight + 1)) return null;
    // 露着的那句自己先去掉一遍，剩下的才是行上的字
    const row = plain(body.textContent).replace(plain(body.querySelector('.item-row-snippet')?.textContent ?? ''), '');
    return row.includes(plain(snippet)) || null;
  }
  return marks.some((mark) => {
    const box = mark.getBoundingClientRect();
    for (let up = mark.parentElement; up && up !== body.parentElement; up = up.parentElement) {
      if (getComputedStyle(up).overflow === 'visible') continue;
      const clip = up.getBoundingClientRect();
      if (box.bottom > clip.bottom + 0.5 || box.top < clip.top - 0.5) return false;
    }
    return true;
  });
}
