// 底下那个框现在怎么样：开着没有、打了什么字、放着哪些条件、正在挑哪一种、展没展开说过的话。⌘F、⇧⌘F、工具栏的放大镜都只是叫 openBar，
// ⌘J 是 askBar，框照这一份画。
// 点「存到知识库」是 openKeep：展开、把要整理的几条交给框去说（AskBar 里说完就清掉）。
// 点到别处：收起来，打了一半的字和条件还在，回来接着打；一个字都没有的，条件也不留。Esc 是不要了，一起清掉。
import { useSyncExternalStore } from 'react';
import { createStore } from '../../parts';
import { BLANK, type Conditions, type Kind } from '../../search';

/** 选中的一段字；在报告正文里的，连那一段开头的字一起（页面在那一段上写了 data-passage）；在主题页的一句里的，连是哪一句（data-claim） */
export interface Quoted {
  text: string;
  passage?: string;
  claim?: string;
}

export interface Bar {
  /** 开着：光标在里面 */
  on: boolean;
  text: string;
  /** 放着的条件；打的字在 text 里，不在这里 */
  query: Conditions;
  /** 正在从上面列的里头挑哪一种条件；挑的时候框里打的字先收在 kept 里，挑完放回去 */
  picking: Kind | null;
  kept: string;
  /** 展开着说过的话。光标不在框里也开着，边看别的边对照 */
  talk: boolean;
  /** ⌘J 时选中的那段字，说的时候一起交过去 */
  quote: Quoted | null;
  /** ⌘F 叫开的：是来搜的，写好的标注这一回先不带 */
  seek: boolean;
  /** 要一起整理的几条收藏：框接过去说了就清掉。topic 是要补进去的那一页 */
  keep: Keep | null;
  /** 每叫开一回加一：光标放进去，里面的字全选上 */
  turn: number;
}

export interface Keep {
  items: readonly number[];
  topic?: string;
}

const START: Bar = { on: false, text: '', query: BLANK, picking: null, kept: '', talk: false, quote: null, seek: false, keep: null, turn: 0 };
export const bar = createStore(START);
export const useBar = () => useSyncExternalStore(bar.subscribe, bar.get);

const set = (change: Partial<Bar>) => bar.set({ ...bar.get(), ...change });

/** 打了一半的字：正在挑条件的，是挑之前打的 */
const draft = ({ picking, kept, text }: Bar) => (picking ? kept : text);

/** 叫开它，放好这些条件；没写的什么条件都不放。条件里没带字的，打了一半的接着用。展开着的收起来：是来搜的 */
export function openBar(query: Conditions | null = null) {
  const was = bar.get(), text = query?.q || draft(was);
  set({ ...START, on: true, seek: true, query: { ...(query ?? BLANK), q: '' }, text, turn: was.turn + 1 });
}

/** ⌘J：把光标放进去，跟助手说话。quote 是页面上选中的那段字；展开着的照旧展开 */
export function askBar(quote: Quoted | null) {
  const was = bar.get();
  set({ ...START, on: true, talk: was.talk, quote: quote ?? was.quote, text: draft(was), turn: was.turn + 1 });
}

/** ⌘J：光标不在里面就放进去，带上页面上选中的那段字；已经在里面的收起来 */
export const toggleAsk = () => (bar.get().on ? foldBar() : askBar(picked()));

/** 那一段开头带这么多字，认得出是哪一段就够 */
const PASSAGE = 80;
function picked(): Quoted | null {
  const at = getSelection(), text = String(at).trim();
  if (!at?.rangeCount || !text) return null;
  const node = at.getRangeAt(0).startContainer, el = node instanceof Element ? node : node.parentElement;
  const passage = el?.closest('[data-passage]')?.textContent?.trim().slice(0, PASSAGE);
  const claim = el?.closest<HTMLElement>('[data-claim]')?.dataset.claim?.split(' ')[0];
  return { text, ...(passage && { passage }), ...(claim && { claim }) };
}

/** 展开说过的话，光标放进去接着说 */
export function openTalk() {
  const was = bar.get();
  set({ ...START, on: true, talk: true, text: draft(was), quote: was.quote, turn: was.turn + 1 });
}
/** 点了「存到知识库」、主题页上的「补进来」：展开，一起整理这几条 */
export function openKeep(items: readonly number[], topic?: string) {
  const was = bar.get();
  set({ ...START, on: true, talk: true, text: draft(was), keep: { items, ...(topic && { topic }) }, turn: was.turn + 1 });
}
export const keepTaken = () => set({ keep: null });
/** 答完了自己展开：不抢光标 */
export const showTalk = () => set({ talk: true });

/** 都收起来，打了一半的字还在 */
export const foldBar = () => {
  leaveBar();
  set({ talk: false });
};

/** 展开着的收起来；没展开回 false */
export const foldOpen = () => {
  if (!bar.get().talk) return false;
  foldBar();
  return true;
};

/** 话交出去了：框里空出来。展开着的接着展开 */
export const saidBar = () => set({ text: '', quote: null, query: BLANK, picking: null, kept: '', on: bar.get().talk && bar.get().on });
export const dropQuote = () => set({ quote: null });

/** 点进框里：接着上回的 */
export const enterBar = () => bar.get().on || set({ on: true });

/** 点到别处去了 */
export function leaveBar() {
  const was = bar.get(), text = draft(was), typed = text.trim() !== '';
  if (was.on) set({ on: false, seek: false, picking: null, kept: '', text, query: typed ? was.query : BLANK, quote: typed ? was.quote : null });
}

/** 不要了、已经搜了：展开着的也收起来 */
export const clearBar = () => set({ ...START, turn: bar.get().turn });

export const typeInBar = (text: string) => set({ text });
export const putQuery = (query: Conditions) => set({ query });

export function startPick(kind: Kind) {
  const { picking, text, kept } = bar.get();
  set({ picking: kind, text: '', kept: picking ? kept : text });
}
export const endPick = () => set({ picking: null, text: bar.get().kept, kept: '' });

/** 挑好了一个：打着字找到的，那几个字已经变成胶囊了，不留 */
export function pickedOne(query: Conditions) {
  const { picking, kept } = bar.get();
  set({ query, picking: null, text: picking ? kept : '', kept: '' });
}
