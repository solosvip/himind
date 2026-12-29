// 假外框的选题写没写过：第几条是哪一种照号算（二十四条里四条已写、两条已过时、两条日子过了），标了、撤了的记在改过的那份里（fakeLibrary.ts）。
import type { IdeaState } from '../knowledge/entry';

export interface FakeIdea {
  state: IdeaState;
  at?: string;
  url?: string;
  due?: string;
  late?: boolean;
}

/** 发出去的几篇：公众号、没贴、小红书、别的网站 */
const LINKS = ['https://mp.weixin.qq.com/s/sample-brew', undefined, 'https://www.xiaohongshu.com/explore/sample-leaf', 'https://blog.example.com/chain'];
const NOW = Date.parse('2026-12-23T09:00:00Z');
const daysAgo = (days: number) => new Date(NOW - days * 86400000).toISOString().replace('.000', '');

function first(i: number): FakeIdea {
  if (i % 6 === 5) {
    const url = LINKS[Math.floor(i / 6) % LINKS.length];
    return { state: 'written', at: daysAgo(i % 24), ...(url ? { url } : {}) };
  }
  if (i % 12 === 8) return { state: 'passed', at: daysAgo(i % 24) };
  if (i % 12 === 3) return { state: 'unwritten', due: '2026-12-12', late: true };
  if (i % 12 === 1) return { state: 'unwritten', due: '2027-03-20' };
  return { state: 'unwritten' };
}
/** 二十四条一轮：先算好，编三万条时不用一条条现算（量打开要多快的检查把假后台这一截也算在里面） */
const ROUND = Array.from({ length: 24 }, (_, i) => first(i));
/** 第 i 条一开始是什么样 */
export const ideaAt = (i: number): FakeIdea => ROUND[i % 24]!;

/** 「时效」那一栏写的 */
export const dueText = (i: number): string => ({ 3: '要赶在 12 月 12 日以前', 1: '要赶在 3 月 20 日换季以前' })[i % 12] ?? '一直能写';

/** 标成另一种；网址写错了回 null。日子照后台的规矩：还是原来那一种的不变，未写的没有 */
export function markedIdea(was: FakeIdea, state: IdeaState, typed = ''): FakeIdea | null {
  const text = typed.trim();
  const url = /https?:\/\/[^\s/]+\.[^\s，。]+/.exec(text)?.[0] ?? (/^[\w-]+(\.[\w-]+)+(\/\S*)?$/.test(text) ? `https://${text}` : undefined);
  if (state === 'written' && text && !url) return null;
  const { due } = was;
  const kept = due ? { due } : {};
  if (state === 'unwritten') return { state, ...kept, ...(due && due < '2026-12-23' ? { late: true } : {}) };
  const at = was.state === state ? was.at! : new Date().toISOString().replace(/\.\d+/, '');
  return { state, at, ...kept, ...(state === 'written' && url ? { url } : {}) };
}

/** 一种里的几条排先后：未写的日子过了的在最后，另外两种刚标的在前 */
export function inOrder(state: IdeaState, all: readonly { i: number; idea: FakeIdea }[]): readonly { i: number; idea: FakeIdea }[] {
  const kept = all.filter((one) => one.idea.state === state);
  if (state === 'unwritten') return [...kept.filter((one) => !one.idea.late), ...kept.filter((one) => one.idea.late)];
  return kept.sort((a, b) => b.idea.at!.localeCompare(a.idea.at!));
}
