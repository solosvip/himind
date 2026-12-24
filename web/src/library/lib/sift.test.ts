import { describe, expect, it } from 'vitest';
import type { EntryRow } from '../../bridge';
import { sift, sifting } from './sift';

const row = (title: string, claims: [string, string][], starred = false) =>
  ({ id: title, title, starred, item: { author: '阿树' }, claims: claims.map(([kind, text]) => ({ id: text, kind, text })) }) as unknown as EntryRow;
const rows = [row('上链条油', [['数据', '三百公里一次'], ['做法', '擦掉多余的油']], true), row('冲咖啡', [['观点', '浅烘用热水']])];
const texts = (list: readonly EntryRow[]) => list.flatMap((one) => (one.claims ?? []).map((claim) => claim.text));

describe('列表上头挑和找', () => {
  it('只看一类：别的句子不摆，一句都不剩的那组整组拿掉（防空着一组题目）', () => {
    expect(texts(sift(rows, 'look', { only: '数据', q: '' }))).toEqual(['三百公里一次']);
  });
  it('找字：句子里有的留那句，题目或作者里有的整组留着', () => {
    expect(texts(sift(rows, 'look', { only: '全部', q: '热水' }))).toEqual(['浅烘用热水']);
    expect(texts(sift(rows, 'look', { only: '全部', q: '链条' }))).toEqual(['三百公里一次', '擦掉多余的油']);
    expect(sift(rows, 'look', { only: '全部', q: '阿树' })).toHaveLength(2);
  });
  it('选题只看标星的', () => {
    expect(sift(rows, 'pick', { only: '已标星', q: '' }).map((one) => one.title)).toEqual(['上链条油']);
  });
  it('什么都没挑：不用把全部要来', () => {
    expect(sifting({ only: '全部', q: '  ' })).toBe(false);
  });
});
