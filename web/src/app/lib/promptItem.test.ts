import { beforeEach, expect, test, vi } from 'vitest';
import type { Item, Prompt, Result } from '../../bridge';
import { navGo, TRASH } from '../../nav';
import { showToast } from '../../parts';
import { openPromptItem } from './promptItem';

vi.mock('../../parts', async (load) => ({ ...(await load<typeof import('../../parts')>()), showToast: vi.fn() }));
vi.mock('../../nav', async (load) => ({ ...(await load<typeof import('../../nav')>()), navGo: vi.fn() }));

const URL = 'https://example.com/post/1';
const from = (over: Partial<Prompt> = {}) => ({ item: 5, url: URL, ...over }) as Prompt;
const shellWith = (found: Result<Partial<Item>[]>) => ({ lookup: vi.fn(async () => found as Result<Item[]>), openLink: vi.fn() });
const reach = vi.fn();
const said = () => vi.mocked(showToast).mock.calls[0]?.[0];

beforeEach(() => vi.clearAllMocks());

test('到它所在的来源页、停在那一条上；在废纸篓里的到废纸篓', async () => {
  await openPromptItem(shellWith({ ok: true, value: [{ id: 5, source: 'xhs', trashed: false }] }), reach, from());
  expect(navGo).toHaveBeenLastCalledWith({ source: 'xhs', path: [] });
  expect(reach).toHaveBeenLastCalledWith(expect.stringContaining('xhs'), 5);
  await openPromptItem(shellWith({ ok: true, value: [{ id: 5, source: 'xhs', trashed: true }] }), reach, from());
  expect(navGo).toHaveBeenLastCalledWith({ source: 'xhs', path: [TRASH] });
});

test('彻底删掉了的：用浏览器打开原网页；拖进来的没有网页，说一声', async () => {
  const gone = shellWith({ ok: true, value: [] });
  await openPromptItem(gone, reach, from());
  expect(gone.openLink).toHaveBeenCalledWith(URL);
  await openPromptItem(gone, reach, from({ item: null, url: '' }));
  expect([said(), vi.mocked(navGo).mock.calls.length]).toEqual(['原收藏已删除', 0]);
});

test('后台没开：说连不上，不当成删掉了去开网页', async () => {
  const shell = shellWith({ ok: false, reason: 'offline', message: '无法连接后台' });
  await openPromptItem(shell, reach, from());
  expect(said()).toBe('无法连接后台，无法打开原收藏');
  expect(shell.openLink).not.toHaveBeenCalled();
});
