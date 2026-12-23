// 「在做」和标着点不了的按钮：点了不算（第 1 段第 36 张审查出的：第一屏「更换位置」在做时，「开始使用」标着点不了却照样定了位置）。
import type { MouseEvent } from 'react';
import { describe, expect, test, vi } from 'vitest';
import { busyProps } from './busy';

const click = () => {
  const preventDefault = vi.fn();
  return { event: { preventDefault } as unknown as MouseEvent<HTMLButtonElement>, preventDefault };
};

describe('busyProps', () => {
  test('在做、标着 aria-disabled（true 或 "true"）的点了不照办；平常的照办', () => {
    for (const [busy, ariaDisabled] of [[true, undefined], [false, true], [false, 'true']] as const) {
      const onClick = vi.fn();
      const { event, preventDefault } = click();
      busyProps(busy, onClick, ariaDisabled).onClick(event);
      expect(onClick, `busy=${busy} aria-disabled=${ariaDisabled}`).not.toHaveBeenCalled();
      expect(preventDefault).toHaveBeenCalled();
    }
    for (const ariaDisabled of [undefined, false, 'false'] as const) {
      const onClick = vi.fn();
      busyProps(false, onClick, ariaDisabled).onClick(click().event);
      expect(onClick, `aria-disabled=${ariaDisabled}`).toHaveBeenCalledTimes(1);
    }
  });

  test('读屏软件念「在忙」「点不了」：在做的也标 aria-disabled', () => {
    expect(busyProps(true, undefined)).toMatchObject({ 'aria-busy': true, 'aria-disabled': true });
    expect(busyProps(false, undefined, true)).toMatchObject({ 'aria-busy': undefined, 'aria-disabled': true });
    expect(busyProps(false, undefined)).toMatchObject({ 'aria-busy': undefined, 'aria-disabled': undefined });
  });
});
