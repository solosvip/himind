import { describe, expect, it } from 'vitest';
import { ageOf } from './age';

const now = Date.parse('2026-10-31T12:00:00Z');

describe('收藏的新旧分档', () => {
  it('三天内、一周内、一个月内、更早，从 3 数到 0', () => {
    expect(ageOf('2026-10-30T12:00:00Z', now)).toBe(3);
    expect(ageOf('2026-10-26T12:00:00Z', now)).toBe(2);
    expect(ageOf('2026-10-10T12:00:00Z', now)).toBe(1);
    expect(ageOf('2026-09-01T12:00:00Z', now)).toBe(0);
  });
});
