import { describe, expect, it } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseFinds } from './findProtocol';
import { createShell } from './shell';

describe('新建分类以后找一遍（FindAPI，快速决策和技能第 15 张）', () => {
  it('读得懂后台回的四种：等着点、在找、停下了（写着为什么）、找到了哪几条', () => {
    const finds = parseFinds(samples.finds);
    expect(finds?.map((one) => one.state)).toEqual(['offered', 'finding', 'stopped', 'done']);
    expect(finds?.[1]).toMatchObject({ category: 4, asked: 40, total: 134, found: [], problem: '' });
    expect(finds?.[2]?.problem).toBe('所选模型的密钥不对，请到设置的「模型」里检查');
    expect(finds?.[1]?.waiting).toEqual({ until: new Date('2026-12-15T08:00:00Z'), why: 'busy' });
    expect(finds?.[0]?.waiting).toBeNull();
    // 要他去改的，带着为什么（待定第 300 张）
    const until = '2026-12-15T08:00:00Z', refused = { until, why: 'refused', problem: '余额不足' };
    expect(parseFinds({ finds: [{ ...samples.finds.finds[1], waiting: refused }] })?.[0]?.waiting).toEqual({ ...refused, until: new Date(until) });
    expect(finds?.[3]?.found.map((one) => one.id)).toEqual([7]);
    expect(parseFinds({ finds: [] })).toEqual([]);
  });

  it('写错了的整段不认（防：读成一半，那一行写出不对的数）', () => {
    const one = samples.finds.finds[0] as object;
    expect(parseFinds({})).toBeNull();
    expect(parseFinds({ finds: [{ ...one, state: 'waiting' }] })).toBeNull();
    expect(parseFinds({ finds: [{ ...one, total: -1 }] })).toBeNull();
    expect(parseFinds({ finds: [{ ...one, found: [{}] }] })).toBeNull();
    expect(parseFinds({ finds: [{ ...one, problem: 3 }] })).toBeNull();
    expect(parseFinds({ finds: [{ ...one, waiting: { until: '不是时间', why: 'busy' } }] })).toBeNull();
    expect(parseFinds({ finds: [{ ...one, waiting: { until: '2026-12-15T08:00:00Z', why: 'later' } }] })).toBeNull();
  });

  it('点「查找」发的和样例一样；不是从头找的不带 again', () => {
    const sent: { body?: string }[] = [];
    const shell = createShell({ post: (message) => sent.push(message as { body?: string }), listen: () => {} });
    void shell.filing.finds.start([3], true);
    expect({ ...sent.at(-1), id: samples.webToShell.startFind.id }).toEqual(samples.webToShell.startFind);
    void shell.filing.finds.start([3]);
    expect(sent.at(-1)?.body).toBe('{"categories":[3]}');
  });
});
