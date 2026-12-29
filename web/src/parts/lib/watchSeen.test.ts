import { afterEach, expect, it, vi } from 'vitest';
import { watchSeen } from './watchSeen';

type Tell = (told: IntersectionObserverEntry[]) => void;

afterEach(() => vi.unstubAllGlobals());

// 一下跳到很下面、名单又跟着长高：停在顶上的那条先被挤过线，马上又退回来，两条消息一次到
it('攒了几条一次给的，只认最后那条', () => {
  let tell: Tell = () => {};
  const asked: IntersectionObserverInit[] = [];
  vi.stubGlobal('IntersectionObserver', class {
    constructor(told: Tell, within: IntersectionObserverInit) {
      tell = told;
      asked.push(within);
    }
  });
  const seen: boolean[] = [];
  watchSeen((now) => seen.push(now.isIntersecting), { rootMargin: '-70px 0px 0px 0px' });
  const one = (isIntersecting: boolean) => ({ isIntersecting }) as IntersectionObserverEntry;
  tell([one(false), one(true)]);
  tell([one(false)]);
  expect(seen).toEqual([true, false]);
  expect(asked).toEqual([{ rootMargin: '-70px 0px 0px 0px' }]);
});
