import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { Result } from '../../bridge';
import { showToast } from '../../parts';
import { createTranslating } from './translating';

vi.mock('../../parts', async (load) => ({ ...(await load<typeof import('../../parts')>()), showToast: vi.fn(() => ({ id: 0, close: () => {} })) }));

/** 后台哪一刻回话由测试定：done 是翻完，told 是问到翻到几成，renewed 是名单里也有了 */
function ready() {
  const did: string[] = [], waits = { done: [] as ((one: Result<number[]>) => void)[], told: [] as ((one: Result<number>) => void)[], renewed: () => {} };
  const one = createTranslating({
    translate: (id) => (did.push(`翻 ${id}`), new Promise((go) => waits.done.push(go))),
    translating: () => new Promise((go) => waits.told.push(go)),
  }, {
    renew: (ids) => (did.push(`要 ${ids.join()}`), new Promise((go) => (waits.renewed = go))),
  }, {
    look: (id, face) => void did.push(`看 ${id} ${face}`),
  });
  return { one, did, waits, pickModel: vi.fn() };
}
/** 等手上的几句话都传到 */
const settled = () => vi.advanceTimersByTimeAsync(0);
const said = () => vi.mocked(showToast).mock.calls.at(-1);

beforeEach(() => {
  vi.useFakeTimers();
  vi.mocked(showToast).mockClear();
});
afterEach(() => vi.useRealTimers());

test('翻着时隔一会儿问一句翻到几成；名单里也有了才换过去看（防：换过去那一下还是英文）', async () => {
  const { one, did, waits, pickModel } = ready();
  void one.run(6, pickModel);
  // 正翻着的再点，不另翻一遍
  void one.run(6, pickModel);
  expect([one.get().get(6), did]).toEqual([0, ['翻 6']]);
  await vi.advanceTimersByTimeAsync(1000);
  waits.told[0]!({ ok: true, value: 35 });
  await settled();
  expect(one.get().get(6)).toBe(35);
  waits.done[0]!({ ok: true, value: [6] });
  await settled();
  expect([one.get().get(6), did]).toEqual([35, ['翻 6', '要 6']]);
  waits.renewed();
  await settled();
  expect([one.get().size, did]).toEqual([0, ['翻 6', '要 6', '看 6 chinese']]);
  expect(showToast).not.toHaveBeenCalled();
});

test('问的那会儿翻完了，晚到的那句不算（防：翻好了，按钮又变回翻着的样子）', async () => {
  const { one, waits, pickModel } = ready();
  void one.run(6, pickModel);
  await vi.advanceTimersByTimeAsync(1000);
  waits.done[0]!({ ok: true, value: [6] });
  await settled();
  waits.renewed();
  await settled();
  waits.told[0]!({ ok: true, value: 80 });
  await settled();
  expect(one.get().size).toBe(0);
  await vi.advanceTimersByTimeAsync(5000);
  expect(waits.told).toHaveLength(1);
});

test('没翻成的不换过去，说一声为什么；翻过一半的说翻好的还在；没选模型的带一颗去设置', async () => {
  const { one, did, waits, pickModel } = ready(), failed = { ok: false, reason: 'failed', message: '模型繁忙' } as const;
  void one.run(6, pickModel);
  waits.done[0]!(failed);
  await settled();
  expect([one.get().size, said()![0]]).toEqual([0, '翻译失败：模型繁忙']);
  void one.run(6, pickModel);
  await vi.advanceTimersByTimeAsync(1000);
  waits.told[0]!({ ok: true, value: 70 });
  await settled();
  waits.done[1]!(failed);
  await settled();
  expect(said()![0]).toBe('翻译中断：模型繁忙。已翻译的部分已保留');
  void one.run(6, pickModel);
  waits.done[2]!({ ok: false, reason: 'unset', message: '未选择翻译模型' });
  await settled();
  expect(said()![0]).toBe('未选择翻译模型');
  said()![1]!.actions!.find((each) => each.label === '打开设置')!.onClick();
  expect(pickModel).toHaveBeenCalledTimes(1);
  expect(did.filter((each) => !each.startsWith('翻'))).toEqual([]);
});
