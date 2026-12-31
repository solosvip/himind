// 一行后面跟着的字（第 35 张知识库工单）：只在什么时候算数、哪天起、到哪天为止，旧的那句为什么不算数了。
import { expect, test } from 'vitest';
import type { Claim, Moment, Past } from '../../../bridge';
import { citedIn } from '../prose';
import { endText, happenedOn, onText, rowsOf, whenText } from './rows';

const NOW = new Date(2026, 11, 30, 12);
const plain = { holds: null, since: null, until: null, short: null, text: '磨到第 14 格', was: [] };
const when = (more: Partial<Claim>, happened = false) => whenText({ ...plain, ...more }, happened, NOW);

test('日子知道多少写多少，不是今年的带上年份（防：只知道是八月，写成 8 月 1 日）', () => {
  expect(['2026-08-15', '2026-08', '2025-08-15', '2025-08', '2025'].map((on) => onText(on, NOW))).toEqual(['8月15日', '8月', '2025年8月15日', '2025年8月', '2025年']);
});

test('条件读成一句：是时候、地方的写「只在」，是哪一种的写「仅限」，自己写清了的照原样', () => {
  expect(['屋里不到 15 度的时候', '浅烘的豆子', 'V60 滤杯', '只有周末这样'].map((holds) => when({ holds })))
    .toEqual(['只在屋里不到 15 度的时候', '仅限浅烘的豆子', '仅限 V60 滤杯', '只有周末这样']);
});

test('哪天起、到哪天为止；是那天发生的事不写「起」；话里已经写着这一天的不再写一遍', () => {
  expect(when({ holds: '浅烘的豆子', since: '2026-11-05', until: '2027-03-01' })).toBe('仅限浅烘的豆子，11月5日起，到 2027年3月1日为止');
  expect(when({ since: '2026-11' }, true)).toBe('11月');
  // 防：「仅限浅烘的豆子，11月5日」读着像只在那一天算数
  expect([{ holds: '浅烘的豆子' }, { until: '2027-03-01' }, { was: ['s0'] }].map((more) => when({ since: '2026-11-05', ...more }, true)))
    .toEqual(['仅限浅烘的豆子，11月5日起', '11月5日起，到 2027年3月1日为止', '11月5日起']);
  expect(when({ since: '2026-11-05', short: '11 月 5 日换的' })).toBe('');
  expect(when({ since: '2026-11-05', text: '2026-11-05 换的磨豆机' })).toBe('');
  // 防：只办了一天的事写成「11月5日起，到 11月5日为止」
  expect([{}, { holds: '浅烘的豆子' }].map((more) => when({ since: '2026-11-05', until: '2026-11-05', ...more }))).toEqual(['11月5日', '仅限浅烘的豆子，11月5日']);
});

test('旧的那句：到哪天为止、为什么；当时就说错了的写「说错了」', () => {
  const end = (more: Partial<Past>) => endText({ state: 'changed', until: null, why: '', ...more }, NOW);
  expect([end({ until: '2026-11-05', why: '92 度还是酸' }), end({ state: 'wrong', until: '2026-11-05', why: '他记错了' }), end({ state: 'ended' })])
    .toEqual(['到 11月5日为止，92 度还是酸', '说错了，他记错了', '不再算数']);
});

test('时间线上写着的那天就是这一句自己的日子；写的是发布的日子的不算（防：一条推文是 10 月 1 日发的，写成那天起才这样）', () => {
  const claims = [{ id: 's1', since: '2026-11-05' }, { id: 's2', since: '2026-10-01' }, { id: 's3', since: '2026-09' }] as Claim[];
  const moment = (on: string, id: string, published = false) => ({ on, claims: [id], published }) as unknown as Moment;
  expect([...happenedOn([moment('2026-11-05', 's1'), moment('2026-10-01', 's2', true), moment('2026-09-10', 's3')], claims)]).toEqual(['s1']);
});

test('一行一条说法：有短句写短句，没有写整句；话里抄来的脚注不当记号认（防：一行后面多出一片别人的叶子）', () => {
  const { rows } = rowsOf([
    { id: 's1', label: '手摇磨', short: '第 14 格', text: '手摇磨用第 14 格' },
    { id: 's2', label: null, short: null, text: '滤纸先冲一遍[^3]' },
  ] as Claim[], NOW);
  expect(rows.map((row) => [row.name, citedIn([row.line])])).toEqual([['手摇磨', ['s1']], ['', ['s2']]]);
  expect(rows.map((row) => row.line.flatMap((run) => [...run.body, ...run.tail]).map((one) => one.text).join(''))).toEqual(['第 14 格', '滤纸先冲一遍']);
});
