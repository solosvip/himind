import { describe, expect, it } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseFilingsRetried, parseStuck } from './filingProtocol';
import { parseItems } from './protocol';
import { createShell } from './shell';

describe('自动放分类没问通的（FilingAPI）', () => {
  it('读得懂后台回的：哪几条、为什么；一条都没有时不写原因', () => {
    const stuck = parseStuck(samples.stuckFilings);
    expect(stuck?.items.map((one) => one.id)).toEqual([7]);
    expect(stuck?.problem).toBe('密钥无效或已过期');
    expect(stuck?.stopped).toBeNull();
    expect(parseStuck({ items: [] })).toEqual({ items: [], problem: '', stopped: null });
  });

  it('整队停着的：为什么、几点自己再试、还剩几条；正在试的不写几点；写坏了整段不认（待定第 300 张）', () => {
    const { until, ...held } = { items: [], stopped: '余额不足', until: '2026-12-31T03:20:00Z', waiting: 12 };
    expect(parseStuck({ ...held, until })?.stopped).toEqual({ why: '余额不足', until: new Date(until), left: 12 });
    expect(parseStuck(held)?.stopped).toEqual({ why: '余额不足', until: null, left: 12 });
    expect(parseStuck({ ...held, waiting: undefined })).toBeNull();
    expect(parseStuck({ ...held, until: '明天' })).toBeNull();
  });

  it('写错了的不认（防：读成没有失败的，用户不知道出了错）', () => {
    expect(parseStuck({})).toBeNull();
    expect(parseStuck({ items: [], problem: 3 })).toBeNull();
    expect(parseFilingsRetried({ retried: [7] })).toEqual([7]);
    expect(parseFilingsRetried({ retried: ['7'] })).toBeNull();
  });

  it('每一条里哪几个分类是 AI 放的：没写就没有，写坏了整段不认', () => {
    const item = (samples.stuckFilings.items[0] ?? {}) as object;
    expect(parseItems({ items: [item] })?.[0]?.aiCategories).toEqual([2]);
    expect(parseItems({ items: [{ ...item, ai_categories: undefined }] })?.[0]?.aiCategories).toBeUndefined();
    expect(parseItems({ items: [{ ...item, ai_categories: ['2'] }] })).toBeNull();
  });

  it('「可能是」哪几个：照写的先后，没写就没有，写坏了整段不认；说「不是」发的和样例一样（第 13 张）', () => {
    const item = samples.maybeItem as object;
    expect(parseItems({ items: [item] })?.[0]?.maybeCategories).toEqual([3, 1]);
    expect(parseItems({ items: [{ ...item, maybe_categories: undefined }] })?.[0]?.maybeCategories).toBeUndefined();
    expect(parseItems({ items: [{ ...item, maybe_categories: [0] }] })).toBeNull();
    const sent: object[] = [];
    const shell = createShell({ post: (message) => sent.push(message), listen: () => {} });
    void shell.filing.refuse(7, 3);
    expect({ ...sent.at(-1), id: samples.webToShell.refuseFiling.id }).toEqual(samples.webToShell.refuseFiling);
  });
});
