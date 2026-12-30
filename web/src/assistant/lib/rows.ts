// 框上面列什么、↑↓ 怎么走、回车做什么（纯函数）。
// 打几个字：最上面一排是对得上的条件（最多两颗，点了变成框里的胶囊）和「＋来源 ＋分类 ＋作者 ＋收藏时间」，下面最多五行，
// 收藏、知识库、提示词都在里面。题目就叫这个的主题排最前，别的主题（没有就是条目）、提示词排在收藏后面，各最多一行。
// 放了条件的只列收藏；只在知识库里找的列主题、主题里的句子和条目。正在挑哪一种条件（或者 @、# 开头）时，列的是能挑的。
import type { FoundClaim, FoundEntry, FoundTopic, Item, Prompt } from '../../bridge';
import { KB } from '../../nav';
import { hasCondition, isSentence, type Conditions, type Suggestion } from '../../search';
import { gist } from '../../tweet';
import type { Found } from './useFound';

export const MOST = 5;
/** 打着字时，对得上的条件最多露几颗 */
const MOST_HINTS = 2;

export type Row =
  | { key: string; kind: 'item'; item: Item }
  | { key: string; kind: 'topic'; topic: FoundTopic }
  | { key: string; kind: 'claim'; claim: FoundClaim }
  | { key: string; kind: 'entry'; entry: FoundEntry }
  | { key: string; kind: 'prompt'; prompt: Prompt };

/** 这几个词里哪个在这段字里 */
export const holds = (text: string, words: readonly string[]) => words.some((word) => text.toLowerCase().includes(word.toLowerCase()));

const topicRow = (topic: FoundTopic): Row => ({ key: `topic-${topic.id}`, kind: 'topic', topic });
const claimRow = (claim: FoundClaim): Row => ({ key: `claim-${claim.id}`, kind: 'claim', claim });
const entryRow = (entry: FoundEntry): Row => ({ key: `entry-${entry.id}`, kind: 'entry', entry });

export function rowsOf(found: Found | null, query: Conditions, words: readonly string[]): Row[] {
  if (!found || !words.length) return [];
  const { topics, claims, entries } = found;
  if (query.source === KB) return [...topics.map(topicRow), ...claims.map(claimRow), ...entries.map(entryRow)].slice(0, MOST);
  const named = topics.find((one) => holds(one.name, words)), prompt = found.prompts[0];
  const known = named ? undefined : [...topics.map(topicRow), ...entries.map(entryRow)][0];
  const items = found.items.slice(0, MOST - (named || known ? 1 : 0) - (prompt ? 1 : 0)).map((item): Row => ({ key: `item-${item.id}`, kind: 'item', item }));
  return [
    ...(named ? [topicRow(named)] : []),
    ...items,
    ...(known ? [known] : []),
    ...(prompt ? [{ key: `prompt-${prompt.id}`, kind: 'prompt', prompt } as const] : []),
  ];
}

/** 露在那一排里的条件：名字对得上的前两颗 */
export const hintsOf = (list: readonly Suggestion[]) => list.slice(0, MOST_HINTS);

export function suggestionKey(one: Suggestion): string {
  if (one.kind === 'author') return `author-${one.source}/${one.author.id}`;
  if (one.kind === 'category') return `category-${one.category.id}`;
  return one.kind === 'time' ? `time-${one.time}` : `source-${one.source.id}`;
}

/** ↑↓：up 是上面那一排（从左到右），down 是下面一行行的，end 是最末尾回车以外的另一种用法；都没停着是 null。↓ 先到第一行，从第一行再往上到那一排，两头接着光标在框里；一行都没有时先到那一排 */
export function stepTo(at: string | null, way: 1 | -1, up: readonly string[], down: readonly string[], end: readonly string[] = []): string | null {
  const line = [...up].reverse().concat(down, end);
  if (!line.length) return null;
  if (at === null || !line.includes(at)) return way < 0 ? line.at(-1)! : line[down.length || !up.length ? up.length : up.length - 1]!;
  return line[line.indexOf(at) + way] ?? null;
}

/** 挑某一种条件时：一直停着一个，头尾接上 */
export function cycle(at: number, way: 1 | -1, count: number): number {
  return count ? (at + way + count) % count : 0;
}

export type Enter =
  /** 还没有可搜的 */
  | 'none'
  | 'pick'
  | 'open'
  /** 去搜到的那一页 */
  | 'list'
  /** 收藏里没有，知识库、提示词里有 */
  | 'library'
  | 'prompts';

export interface EnterInput {
  query: Conditions;
  /** 打的字，去掉两头空白 */
  q: string;
  /** 正在挑条件 */
  picking: boolean;
  /** 停在条件上、停在一行上 */
  on: 'hint' | 'row' | null;
  /** 问回来的；还没回来是 null */
  found: Found | null;
  /** 开着语义搜索 */
  semantic: boolean;
}

export function enterDoes({ query, q, picking, on, found, semantic }: EnterInput): Enter {
  if (picking || on === 'hint') return 'pick';
  if (on === 'row') return 'open';
  if (query.source === KB) return q ? 'library' : 'none';
  if (!hasCondition({ ...query, q })) return 'none';
  // 收藏里一条都没有，别处有的去别处；没问成、问的时候说不准的照旧去搜到的那一页
  if (!found || found.failed || found.items.length || !q || byMeaning(q, semantic)) return 'list';
  return knows(found) ? 'library' : found.prompts.length ? 'prompts' : 'list';
}

/** 知识库里有 */
const knows = ({ topics, claims, entries }: Found) => topics.length + claims.length + entries.length > 0;

/** 打的这几个字哪儿都没有：回车去那一页也是空的，先在框里说。那一页会照意思再找的不说 */
export const nothing = (found: Found, query: Conditions, q: string, semantic: boolean) =>
  q !== '' && !found.failed && !found.items.length && !found.prompts.length && !knows(found) && (query.source === KB || !byMeaning(q, semantic));

/** 搜到的那一页会照意思再找一遍：字对不上的也可能列得出来 */
export const byMeaning = (q: string, semantic: boolean) => q !== '' && (semantic || isSentence(q));

/** 框右边写回车会做什么 */
export function enterText(enter: Enter, { q, found, semantic }: Pick<EnterInput, 'q' | 'found' | 'semantic'>): string {
  switch (enter) {
    case 'none': return '';
    case 'pick': return '选中';
    case 'open': return '打开';
    case 'library': return '在知识库中查看';
    case 'prompts': return '在提示词中查看';
    case 'list': {
      if (byMeaning(q, semantic)) return found?.items.length ? '列出全部' : '搜索';
      return !found || found.failed ? '列出全部' : found.total ? `列出全部 ${found.total} 条` : '搜索';
    }
  }
}

/** 一行里的两句：题目，下面一行接着的话；搜的词不在题目里的，下面写它出现的那一段 */
export function itemWords(item: Item, words: readonly string[]): { title: string; under: string } {
  const own = item.article?.title || item.note?.title || item.video?.title || item.file?.name;
  const { title, rest } = own ? { title: own, rest: item.article?.summary || item.file?.summary || '' } : gistWords(item.lead);
  return { title, under: holds(title, words) ? rest : around(holds(rest, words) ? rest : (item.snippet ?? rest), words) };
}

const gistWords = (lead: string) => {
  const { lead: title, rest } = gist(lead);
  return { title, rest };
};

/** 一行放得下的那一截：词靠后的，从它前面一点写起 */
export function around(text: string, words: readonly string[]): string {
  const line = text.replace(/\s+/g, ' ').trim(), low = line.toLowerCase();
  const at = Math.min(...words.map((word) => low.indexOf(word.toLowerCase())).filter((n) => n >= 0));
  if (!Number.isFinite(at) || at <= SEEN) return line;
  const from = at - BEFORE, gap = /[\s，。！？；：、,.!?;:）)」』》”]+/.exec(line.slice(from, at));
  return `…${line.slice(gap ? from + gap.index + gap[0].length : from)}`;
}
/** 一行前面这么多字一定看得见 */
const SEEN = 22;
const BEFORE = 12;
