// 从一句话走进主题、走进一条收藏的原文，先点中哪一句（第 04、23 张知识库工单）
import { expect, test } from 'vitest';
import type { Claim, Support } from '../../bridge';
import { aimDone, claimFrom, noteAimed, readOriginal } from './aim';

const support = (entry: string, claim: string, removed = false) => ({ entry, claim, removed }) as unknown as Support;
const claim = (id: string, ...supports: Support[]) => ({ id, supports, was: [] }) as unknown as Claim;

const claims = [
  claim('s1', support('e1', 'c1')),
  claim('s2', support('e2', 'c2'), support('e3', 'c3')),
  claim('s3', support('e2', 'c4')),
  claim('s4', support('e4', 'c5', true)),
];
const page = (order: readonly string[]) => ({ byId: new Map(claims.map((one) => [one.id, one])), order });

test('搜到的那一句、条目里的一句、整个条目，都找得到它在主题里是哪一句（防：走进来点着的是别的话，还得自己找）', () => {
  const plan = page(['s1', 's2', 's3', 's4']);
  expect(claimFrom(plan, 's3')).toBe('s3');
  expect(claimFrom(plan, 'c3')).toBe('s2');
  expect(claimFrom(plan, 'e1')).toBe('s1');
});

test('条目有几句进了这个主题：点页上最前面那一句（防：一进来就停在中间，前面那句漏看）', () => {
  expect(claimFrom(page(['s1', 's2', 's3', 's4']), 'e2')).toBe('s2');
  expect(claimFrom(page(['s3', 's1', 's2', 's4']), 'e2')).toBe('s3');
});

test('走来的那一句已经换成了新的：点中换成的那一句（防：从原文、最近更新点过来，什么都没点着）', () => {
  const now = { ...claim('s5', support('e5', 'c6')), was: ['s7', 's6'] };
  expect(claimFrom({ byId: new Map([...claims, now].map((one) => [one.id, one])), order: ['s1', 's5'] }, 's6')).toBe('s5');
});

test('那一句不在了、条目移出了知识库：不硬点一句（防：点着一句不相干的）', () => {
  const plan = page(['s1', 's2', 's3', 's4']);
  expect(claimFrom(plan, 's9')).toBeNull();
  expect(claimFrom(plan, 'e4')).toBeNull();
});

test('从树上一句的依据去看原文：先点中那一句的头一处；只管这一回，不是那条收藏的不算（防：翻到别的来源，也点着一处不相干的）', () => {
  const notes = ['s1', 's2', 's2'].map((claim) => ({ claim }));
  readOriginal('x/1', 'n1', 's2');
  expect(noteAimed('x/2', notes)).toBeNull();
  expect(noteAimed('x/1', [])).toBeNull();
  expect(noteAimed('x/1', notes)).toBe(1);
  aimDone();
  expect(noteAimed('x/1', notes)).toBeNull();
  readOriginal('x/1', 'n1');
  expect(noteAimed('x/1', notes)).toBeNull();
});
