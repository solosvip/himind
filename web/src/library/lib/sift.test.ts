import { describe, expect, it } from 'vitest';
import type { EntryRow } from '../../bridge';
import type { Filter } from './filter';
import { sift, sifting } from './sift';

const row = (title: string, claims: [string, string][], starred = false) =>
  ({ id: title, title, starred, item: { author: '阿树' }, claims: claims.map(([kind, text]) => ({ id: text, kind, text })) }) as unknown as EntryRow;
const rows = [row('上链条油', [['数据', '三百公里一次'], ['做法', '擦掉多余的油']], true), row('冲咖啡', [['观点', '浅烘用热水']])];
const all: Filter = { only: '全部', q: '', state: 'unwritten', starred: false };
const texts = (list: readonly EntryRow[]) => list.flatMap((one) => (one.claims ?? []).map((claim) => claim.text));

describe('列表上头挑和找', () => {
  it('只看一类：别的句子不摆，一句都不剩的那组整组拿掉（防空着一组题目）', () => {
    expect(texts(sift(rows, 'look', { ...all, only: '数据' }))).toEqual(['三百公里一次']);
  });
  it('找字：句子里有的留那句，题目或作者里有的整组留着', () => {
    expect(texts(sift(rows, 'look', { ...all, q: '热水' }))).toEqual(['浅烘用热水']);
    expect(texts(sift(rows, 'look', { ...all, q: '链条' }))).toEqual(['三百公里一次', '擦掉多余的油']);
    expect(sift(rows, 'look', { ...all, q: '阿树' })).toHaveLength(2);
  });
  it('选题只看标星的', () => {
    expect(sift(rows, 'pick', { ...all, starred: true }).map((one) => one.title)).toEqual(['上链条油']);
    expect(sift(rows, 'pick', { ...all, state: 'written' })).toHaveLength(2);
  });
  it('什么都没挑：不用把全部要来；只看标星的要（防：标星的在两百条以后，说一条都没有）', () => {
    expect(sifting({ ...all, q: '  ' })).toBe(false);
    expect(sifting({ ...all, state: 'passed' })).toBe(false);
    expect(sifting({ ...all, starred: true })).toBe(true);
  });
});
