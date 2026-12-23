import { describe, expect, it } from 'vitest';
import type { FeedState, ItemsFeed } from '../../item-list';
import { steadyPick, type Shown } from './useSteadyList';

const feedA = {} as ItemsFeed;
const feedB = {} as ItemsFeed;
const state = (status: FeedState['status'], count: number): FeedState =>
  ({ items: Array.from({ length: count }, (_, id) => ({ id })), start: 0, total: count, counted: true, status, held: null }) as unknown as FeedState;
const all: Shown = { feed: feedA, state: state('ready', 5), place: 'x|all', page: 'x' };

describe('换筛选时摆哪一份（待定第 152 张）', () => {
  it('同一页换了筛选、新的还在装一条都没有：摆上一份，列表的 key 也是上一份的', () => {
    const next: Shown = { feed: feedB, state: state('loading', 0), place: 'x|unread', page: 'x' };
    expect(steadyPick(all, next, false)).toBe(all);
  });

  it('新的到了、出错了、没开后台、等过头了：摆新的', () => {
    expect(steadyPick(all, { feed: feedB, state: state('ready', 2), place: 'x|unread', page: 'x' }, false).place).toBe('x|unread');
    expect(steadyPick(all, { feed: feedB, state: state('failed', 0), place: 'x|unread', page: 'x' }, false).feed).toBe(feedB);
    expect(steadyPick(all, { feed: feedB, state: state('offline', 0), place: 'x|unread', page: 'x' }, false).feed).toBe(feedB);
    expect(steadyPick(all, { feed: feedB, state: state('loading', 0), place: 'x|unread', page: 'x' }, true).feed).toBe(feedB);
  });

  it('换到别的页、头一回打开、同一份还在装：照实摆', () => {
    expect(steadyPick(all, { feed: feedB, state: state('loading', 0), place: 'wechat|all', page: 'wechat' }, false).feed).toBe(feedB);
    expect(steadyPick(null, { feed: feedB, state: state('loading', 0), place: 'x|all', page: 'x' }, false).feed).toBe(feedB);
    expect(steadyPick(all, { ...all, state: state('loading', 0) }, false).state.status).toBe('loading');
  });
});
