import { describe, expect, it } from 'vitest';
import { triesOf } from './useCols';

describe('几格一行摆几格，挨个试', () => {
  it('四格的放不下还能两格一行；三格、两格的不换，免得空出一格', () => {
    expect([4, 3, 2].map((cols) => triesOf(cols, cols))).toEqual([[4, 2], [3], [2]]);
  });

  it('一栏窄了，超过那么多格的不试：四格的直接两格一行，三方争议的直接一方一行', () => {
    expect(triesOf(4, 3)).toEqual([2]);
    expect(triesOf(3, 3)).toEqual([3]);
    expect(triesOf(3, 2)).toEqual([]);
  });
});
