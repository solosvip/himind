// 从一句话走进主题，先点中哪一句（第 04 张知识库工单）
import { expect, test } from 'vitest';
import type { Claim, Support } from '../../bridge';
import { claimFrom } from './aim';

const support = (entry: string, claim: string, removed = false) => ({ entry, claim, removed }) as unknown as Support;
const claim = (id: string, ...supports: Support[]) => ({ id, supports }) as unknown as Claim;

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

test('那一句不在了、条目移出了知识库：不硬点一句（防：点着一句不相干的）', () => {
  const plan = page(['s1', 's2', 's3', 's4']);
  expect(claimFrom(plan, 's9')).toBeNull();
  expect(claimFrom(plan, 'e4')).toBeNull();
});
