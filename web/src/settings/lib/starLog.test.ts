import { describe, expect, it } from 'vitest';
import type { StarLogEntry } from '../../bridge';
import { logRows } from './starLog';

const now = new Date(2026, 11, 25, 9, 0);
const entry = (kind: StarLogEntry['kind'], name: string, at: Date): StarLogEntry => ({ kind, name: `made-up-author/${name}`, at, problem: null });

describe('同步记录（GitHub这条线第 17 张）', () => {
  it('同一天收的合成一行、归档的另一行；半夜收的算它那一天（防：按满 24 小时分，昨晚的写成今天）', () => {
    const rows = logRows([
      entry('saved', 'lamp', new Date(2026, 11, 25, 8, 0)),
      entry('archived', 'kettle', new Date(2026, 11, 25, 0, 5)),
      entry('saved', 'stove', new Date(2026, 11, 25, 0, 1)),
      entry('saved', 'chair', new Date(2026, 11, 24, 23, 59)),
      entry('saved', 'table', new Date(2026, 11, 20, 12, 0)),
    ], now);
    expect(rows.map(({ label, desc }) => `${label}：${desc}`)).toEqual([
      '今天保存了 2 个：lamp、stove', '今天归档了 1 个：kettle，已在 GitHub 上取消星标', '昨天保存了 1 个：chair', '12月20日保存了 1 个：table',
    ]);
  });

  it('一天几百个的只写前面十来个，个数照实写；没收成的不在这里', () => {
    const many = Array.from({ length: 300 }, (_, n) => entry('saved', `lamp-${n}`, now));
    const [row, ...rest] = logRows([...many, entry('failed', 'broken', now)], now);
    expect(rest).toEqual([]);
    expect(row!.label).toBe('今天保存了 300 个');
    expect(row!.desc.endsWith('lamp-11 等')).toBe(true);
  });
});
