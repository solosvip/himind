// 点「已不用」时那一问（备份整理第 11 张，照 12-16 发给用户的小样）：照后台回的多存了哪几条写。
import { describe, expect, test } from 'vitest';
import type { MacExtra, Result } from '../../bridge';
import { retireQuestion } from './macsText';

const places = ['Samsung T7'];
const found = (extra: MacExtra): Result<MacExtra> => ({ ok: true, value: extra });
const items = [
  { source: 'x', title: '独立开发者的第一年：\n从 0 到 1000 个付费用户' },
  { source: 'wechat', title: '一文看懂 Mac 上的本地大模型' },
  { source: 'xhs', title: '' },
];

describe('「已不用」那一问', () => {
  test('多存了几条：要点块写几条，一条一行列前几条、右边写来源，没列完的写还有几条；确认就是并入（防：点了以后那几条留在旧 Mac 上）', () => {
    const { options, merge } = retireQuestion('MacBook Pro', places, found({ name: 'MacBook Pro', count: 5, items }));
    expect(merge).toBe(true);
    expect(options.title).toBe('「MacBook Pro」已不再使用？');
    expect(options.facts).toEqual([['仅在「MacBook Pro」中的收藏', '5 条']]);
    expect(options.list).toEqual([
      ['独立开发者的第一年： 从 0 到 1000 个付费用户', 'X'],
      ['一文看懂 Mac 上的本地大模型', '公众号'],
      ['（无标题）', '小红书'],
    ]);
    expect(options.more).toBe('还有 2 条');
    expect(options.detail).toEqual(['连同图片和视频并入这台 Mac，保留分类、星标和已读状态。', '以后「Samsung T7」只按这台的收藏清理。']);
    expect(options.confirmLabel).toBe('并入这台 Mac');
  });

  test('正好列完的不写还有几条', () => {
    const { options } = retireQuestion('MacBook Pro', places, found({ name: 'MacBook Pro', count: 1, items: items.slice(1, 2) }));
    expect(options.more).toBe('');
  });

  test('没有多存的：和以前一样只问以后只按这台清理，不带并入', () => {
    const { options, merge } = retireQuestion('MacBook Pro', ['Samsung T7', 'NAS'], found({ name: 'MacBook Pro', count: 0, items: [] }));
    expect(merge).toBe(false);
    expect(options).toEqual({ title: '「MacBook Pro」已不再使用？', detail: '以后「Samsung T7」「NAS」只按这台的收藏清理。', confirmLabel: '已不再使用', tone: 'choice' });
  });

  test('读不到它的备份：说为什么，仍然标为不再使用就不并，焦点停在取消上（防：一按回车把那几条丢下）', () => {
    const { options, merge } = retireQuestion('MacBook Pro', places, { ok: false, reason: 'failed', message: '「Samsung T7」未连接' });
    expect(merge).toBe(false);
    expect(options.title).toBe('无法读取「MacBook Pro」的备份');
    expect(options.detail).toEqual(['「Samsung T7」未连接。连接后再点「已不用」。', '如仍标为不再使用，仅在该 Mac 中的收藏不会并入。']);
    expect(options.confirmLabel).toBe('仍然标为不再使用');
    expect(options.initial).toBe('no');
  });

  test('后台说的原因末尾带句号的不重复', () => {
    const { options } = retireQuestion('MacBook Pro', places, { ok: false, reason: 'failed', message: '无法连接服务器。' });
    expect(options.detail?.[0]).toBe('无法连接服务器。连接后再点「已不用」。');
  });
});
