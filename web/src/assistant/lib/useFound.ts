// 边打边找：停手一小会儿，收藏、知识库、提示词一起问；字又变了、条件换了，前一回作废，问回来以前先留着上一回的。
// 不问 AI，知识库只按字找、不把语义模型叫起来。放了条件的只找收藏；只在知识库里找的不问别处。
// 刚打完就按回车的不等停手：latest 马上问（正问着的等它），问回来了再定去哪。
import { useEffect, useRef, useState } from 'react';
import type { FoundClaim, FoundEntry, FoundTopic, Item, Prompt, WindowShell } from '../../bridge';
import { KB } from '../../nav';
import { findPrompts } from '../../prompts';
import { hasCondition, resultSource, searchFilter, type Conditions, type PickData } from '../../search';
import { askedSource } from '../../sources';
import { byMeaning, MOST } from './rows';

export interface Found {
  items: readonly Item[];
  /** 收藏里一共几条；那一页照意思排、数不准的是 null */
  total: number | null;
  topics: readonly FoundTopic[];
  claims: readonly FoundClaim[];
  entries: readonly FoundEntry[];
  prompts: readonly Prompt[];
  /** 收藏没问成（后台没开） */
  failed: boolean;
}

const NOTHING: Found = { items: [], total: null, topics: [], claims: [], entries: [], prompts: [], failed: false };
const PAUSE = 120;
const pickKnown = ({ topics, claims, entries }: Pick<Found, 'topics' | 'claims' | 'entries'>) => ({ topics, claims, entries });

export interface FoundInput {
  shell: WindowShell;
  query: Conditions;
  /** 打的字，去掉两头空白 */
  q: string;
  data: PickData;
  fallbackSource: string;
  /** 现在要不要找：正在挑条件、收着的时候不找 */
  on: boolean;
}

async function look({ shell, query, q, data, fallbackSource }: FoundInput): Promise<Found> {
  if (query.source === KB) {
    const known = await shell.knowledge.find(q, { words: true });
    return { ...NOTHING, ...(known.ok ? pickKnown(known.value) : { failed: true }) };
  }
  const { category, author } = query, only = hasCondition({ ...query, q: '' }) || query.source !== null;
  const scope = {
    source: askedSource(resultSource(query, data, fallbackSource)),
    category: category ?? undefined,
    author: author ?? undefined,
    search: searchFilter({ ...query, q }, new Date()),
  };
  const [page, counts, known, prompts] = await Promise.all([
    q ? shell.page({ ...scope, limit: MOST }) : null,
    byMeaning(q, data.semantic) ? null : shell.counts({ ...scope, edges: [] }),
    q && !only ? shell.knowledge.find(q, { words: true }) : null,
    q && !only ? findPrompts(shell, q) : [],
  ]);
  return {
    items: page?.ok ? page.value.items : [],
    total: counts?.ok ? counts.value.total : null,
    ...pickKnown(known?.ok ? known.value : NOTHING),
    prompts,
    failed: page?.ok === false,
  };
}

export function useFound(input: FoundInput) {
  const { query, q, on, data } = input;
  const asks = on && hasCondition({ ...query, q });
  const key = asks ? JSON.stringify([q, query.source, query.category, query.author, query.time, data.semantic]) : '';
  const [held, setHeld] = useState<{ key: string; found: Found } | null>(null);
  const running = useRef<{ key: string; reply: Promise<Found> } | null>(null);
  const now = useRef({ key, input });
  now.current = { key, input };

  const ask = () => {
    const { key, input } = now.current;
    if (running.current?.key !== key) {
      const reply = look(input);
      running.current = { key, reply };
      void reply.then((found) => now.current.key === key && setHeld({ key, found }));
    }
    return running.current.reply;
  };
  useEffect(() => {
    // 收着的时候收藏可能变了：下回同样的字也重新问
    if (!key) return void (running.current = null);
    const timer = setTimeout(ask, PAUSE);
    return () => clearTimeout(timer);
  }, [key]);

  return {
    /** 摆着的：正好是这几个字的，或者还没问回来先留着的上一回的 */
    shown: key ? (held?.found ?? null) : null,
    /** 正好是这几个字的；还没问回来是 null */
    found: held?.key === key && key ? held.found : null,
    /** 等这几个字的问回来 */
    latest: (): Promise<Found | null> => (now.current.key ? ask() : Promise.resolve(null)),
  };
}
