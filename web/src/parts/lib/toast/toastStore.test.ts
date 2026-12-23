import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { leaveToast, pauseToast, resumeToast, showToast, toastStore, goneToast } from './toastStore';

const live = () => toastStore.snapshot().filter((t) => !t.leaving).map((t) => t.message);

beforeEach(() => vi.useFakeTimers());
afterEach(() => {
  for (const t of toastStore.snapshot()) goneToast(t.id);
  vi.useRealTimers();
});

describe('提示条', () => {
  it('4 秒左右自己走：先变成「在走」（淡出），画完才拿掉', () => {
    showToast('已复制');
    vi.advanceTimersByTime(3900);
    expect(live()).toEqual(['已复制']);
    vi.advanceTimersByTime(200);
    expect(live()).toEqual([]);
    expect(toastStore.snapshot()).toHaveLength(1);
    goneToast(toastStore.snapshot()[0]!.id);
    expect(toastStore.snapshot()).toHaveLength(0);
  });

  it('最多留三条：第四条来时最早那条走，新的在最后', () => {
    for (const n of [1, 2, 3, 4]) showToast(`第 ${n} 条`);
    expect(live()).toEqual(['第 2 条', '第 3 条', '第 4 条']);
  });

  it('鼠标停在上面时不走；离开后接着数，但至少再留 1.5 秒', () => {
    const { id } = showToast('已入库');
    vi.advanceTimersByTime(3500);
    pauseToast(id);
    vi.advanceTimersByTime(10_000);
    expect(live()).toEqual(['已入库']);
    resumeToast(id);
    vi.advanceTimersByTime(1400);
    expect(live()).toEqual(['已入库']);
    vi.advanceTimersByTime(200);
    expect(live()).toEqual([]);
  });

  it('停得短的，离开后只补上剩下的时间', () => {
    const { id } = showToast('已入库');
    vi.advanceTimersByTime(1000);
    pauseToast(id);
    resumeToast(id);
    vi.advanceTimersByTime(2900);
    expect(live()).toEqual(['已入库']);
    vi.advanceTimersByTime(200);
    expect(live()).toEqual([]);
  });

  it('走了的不会被鼠标叫回来；close 和 leaveToast 是同一回事，多叫几次也只走一次', () => {
    const { id, close } = showToast('已移到废纸篓');
    close();
    leaveToast(id);
    resumeToast(id);
    vi.advanceTimersByTime(10_000);
    expect(toastStore.snapshot().map((t) => t.leaving)).toEqual([true]);
  });

  it('不写图标是勾；也可以换别的图标，或者不要图标', () => {
    showToast('a');
    showToast('b', { icon: 'trash' });
    showToast('c', { icon: null });
    expect(toastStore.snapshot().map((t) => t.icon)).toEqual(['check', 'trash', null]);
  });
});
