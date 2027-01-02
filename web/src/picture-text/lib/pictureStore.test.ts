import { beforeEach, describe, expect, test, vi } from 'vitest';
import type { ItemPicture, ShellEvent } from '../../bridge';
import { pictureEntries, readAlready } from './pictureEntries';
import { pictureStore, type PictureShell } from './pictureStore';

const toasts = vi.hoisted(() => [] as { text: string; actions: string[] }[]);
vi.mock('../../parts', () => ({
  showToast: (text: string, options?: { actions?: { label: string }[] }) =>
    void toasts.push({ text, actions: (options?.actions ?? []).map((one) => one.label) }),
}));

const picture = (file: string, over: Partial<ItemPicture> = {}): ItemPicture => ({ file, n: 1, src: null, state: null, text: '', problem: null, ...over });

/** 一个假外框：名单是 list，改了以后 change() 说一声这一条变了 */
function desk(list: ItemPicture[]) {
  const now = { list, copied: [] as string[], read: [] as string[][], asked: 0, refuse: null as string | null, offline: false };
  let tell: (event: ShellEvent) => void = () => {};
  const shell = {
    subscribe: (listener: (event: ShellEvent) => void) => ((tell = listener), () => {}),
    copyText: (text: string) => void now.copied.push(text),
    transcribe: {
      pictures: () => {
        now.asked += 1;
        return Promise.resolve(now.offline ? { ok: false as const, reason: 'offline' as const } : { ok: true as const, value: now.list });
      },
      readPictures: (_item: number, files: readonly string[]) => {
        now.read.push([...files]);
        if (now.refuse) return Promise.resolve({ ok: false as const, reason: 'failed' as const, message: now.refuse });
        now.list = [...now.list.filter((one) => !files.includes(one.file)), ...files.map((file) => picture(file, { state: 'reading' }))];
        return Promise.resolve({ ok: true as const, value: files.length });
      },
    },
  } as unknown as PictureShell;
  const settle = async () => { for (let k = 0; k < 8; k++) await Promise.resolve(); };
  const change = async (next: ItemPicture[], ids: number[] | null = [7]) => {
    now.list = next;
    tell({ type: 'changed', ids } as ShellEvent);
    await settle();
  };
  return { shell, now, change, settle, store: pictureStore(shell), say: (event: ShellEvent) => tell(event) };
}

beforeEach(() => void (toasts.length = 0));

describe('开着一条', () => {
  test('打开要一份，变了再要；别的收藏变了不要；不看了就不再要', async () => {
    const { store, now, change, settle } = desk([picture('1.webp')]);
    const close = store.watch(7);
    await settle();
    expect(store.list(7)).toEqual([picture('1.webp')]);
    await change([picture('1.webp', { state: 'done', text: '水温' })], [8]);
    expect(now.asked).toBe(1);
    await change(now.list);
    expect(store.list(7)![0]!.text).toBe('水温');
    close();
    await change([], null);
    expect(now.asked).toBe(2);
    expect(store.list(7)).toBeNull();
  });

  test('后台断了又连上：再要一份', async () => {
    const { store, now, settle, say } = desk([picture('1.webp')]);
    store.watch(7);
    say({ type: 'agent', online: false } as ShellEvent);
    say({ type: 'agent', online: true } as ShellEvent);
    await settle();
    expect(now.asked).toBe(2);
  });
});

describe('图上右键「复制图内文字」', () => {
  interface Entry { label: string; disabled?: boolean; onSelect?(): void }
  const pick = (shell: PictureShell, file?: string) => pictureEntries(shell, { item: 7, ...(file && { file }) })[0] as Entry;

  test('认过的直接拷走存好的字，不再认一遍', async () => {
    const { shell, store, now, settle } = desk([picture('1.webp', { state: 'done', text: ' 水温 \n' })]);
    store.watch(7);
    await settle();
    expect(readAlready(shell, { item: 7, file: '1.webp' })).toBe(true);
    pick(shell, '1.webp').onSelect!();
    await settle();
    expect(now.copied).toEqual(['水温']);
    expect(now.read).toEqual([]);
    expect(toasts).toEqual([{ text: '已复制图内文字', actions: ['查看'] }]);
  });

  test('没认过的先认这一张，认好了自己拷走；没开着那一行也一样（图片页放大看时）', async () => {
    const { shell, now, change, settle } = desk([picture('a.png')]);
    pick(shell).onSelect!();
    await settle();
    expect(now.read).toEqual([['a.png']]);
    await change([picture('a.png', { state: 'reading' })]);
    expect(now.copied).toEqual([]);
    expect(pick(shell)).toMatchObject({ label: '正在识别图内文字', disabled: true });
    await change([picture('a.png', { state: 'done', text: '虚构的海报' })]);
    expect(now.copied).toEqual(['虚构的海报']);
    // 没有那一行可以展开，不给「查看」
    expect(toasts).toEqual([{ text: '已复制图内文字', actions: [] }]);
  });

  test('评论里的图没认过时不在名单上：照文件名认', async () => {
    const { shell, store, now, change, settle } = desk([picture('1.webp')]);
    store.watch(7);
    await settle();
    pick(shell, '3.webp').onSelect!();
    await settle();
    expect(now.read).toEqual([['3.webp']]);
    await change([picture('1.webp'), picture('3.webp', { state: 'done', text: '评论里的' })]);
    expect(now.copied).toEqual(['评论里的']);
  });

  test('后台没连上：不声不响不行，说一声', async () => {
    const { shell, now, settle } = desk([picture('a.png')]);
    now.offline = true;
    pick(shell).onSelect!();
    await settle();
    expect(toasts.map((one) => one.text)).toEqual(['未能识别图片文字，请重试']);
    expect(now.read).toEqual([]);
  });

  test('没认成、没字、没排上：各说各的，都不拷', async () => {
    const { shell, now, change, settle } = desk([picture('1.webp')]);
    pick(shell, '1.webp').onSelect!();
    await settle();
    await change([picture('1.webp', { state: 'failed', problem: '图片无法读取' })]);
    pick(shell, '1.webp').onSelect!();
    await settle();
    // 又在认了：不拿上回没成的再说一遍
    expect(toasts.map((one) => one.text)).toEqual(['未能识别图内文字：图片无法读取']);
    await change([picture('1.webp', { state: 'done' })]);
    now.refuse = '请先选择模型';
    now.list = [picture('1.webp')];
    pick(shell, '1.webp').onSelect!();
    await settle();
    expect(toasts.map((one) => one.text)).toEqual(['未能识别图内文字：图片无法读取', '图内没有文字', '未能识别图片文字：请先选择模型']);
    expect(now.copied).toEqual([]);
  });
});
