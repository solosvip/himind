import { describe, expect, it } from 'vitest';
import sample from '../../../../../app/Tests/Samples/knowledge/study.json';
import { studyApi, studyOlder, studyState } from './study';

describe('自动读取：和后台对着同一份样例', () => {
  it('每一份都读得懂，没有的是 null', () => {
    const states = sample.states.map((one) => studyState(one));
    expect(states.every(Boolean)).toBe(true);
    expect(states[0]).toMatchObject({ on: false, each: null, week: null, stopped: null, month: { items: 0, money: null } });
    expect(states[1]).toMatchObject({ month: { items: 38, money: { paid: null, worth: 4.56 } }, week: { used: 0.37 } });
    expect(sample.older.map((one) => studyOlder(one)?.count)).toEqual([420, 0]);
    expect(studyOlder(sample.older[0])?.picked).toEqual({ sources: ['x'], categories: [1] });
  });

  it('少一样、写成负数的整个算没读懂（防：花了多少写错，照样画出来）', () => {
    const { today: _, ...less } = sample.states[1]!;
    expect(studyState(less)).toBeUndefined();
    expect(studyState({ ...sample.states[1], each: { paid: -1 } })).toBeUndefined();
  });

  it('挑了哪几样写进地址，都要的不写', () => {
    const asked: (string | null)[][] = [];
    const api = studyApi({
      get: async (_path, params) => (asked.push(params), { ok: false, reason: 'offline', message: '' }) as never,
      send: async () => ({ ok: false, reason: 'offline', message: '' }) as never,
    });
    void api.older({ sources: ['x', 'web'], categories: [] });
    void api.older({ sources: [], categories: [3, 4] });
    expect(asked).toEqual([['sources=x%2Cweb', null], [null, 'categories=3%2C4']]);
  });
});
