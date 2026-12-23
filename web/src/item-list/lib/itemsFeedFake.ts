// 列表数据检查用的假外框：只经桥的入口认得的 Shell，请求排着队，检查里一个个手动回话（itemsFeed.test.ts、itemsFeedSearch.test.ts、rankedFeed.test.ts 共用）。
import type { Item, Page, PageQuery, Result, SemanticQuery, SemanticResults, Shell, ShellEvent } from '../../bridge';
import { createTimeFeed, WINDOW } from './itemsFeed';

export type Asked = { page: PageQuery } | { lookup: number[] } | { semantic: SemanticQuery };

export function fakeShell() {
  const pending: Array<(result: Result<unknown>) => void> = [];
  const listeners = new Set<(event: ShellEvent) => void>();
  const asked: Asked[] = [];
  const wait = <T,>(request: Asked) => {
    asked.push(request);
    return new Promise<Result<T>>((resolve) => pending.push(resolve as (result: Result<unknown>) => void));
  };
  const shell: Shell = {
    page: (query) => wait<Page>({ page: query }),
    lookup: (ids) => wait<Item[]>({ lookup: ids }),
    semantic: (query) => wait<SemanticResults>({ semantic: query }),
    semanticMedia: () => new Promise(() => {}),
    counts: () => new Promise(() => {}),
    detail: () => new Promise(() => {}),
    note: () => new Promise(() => {}),
    media: () => new Promise(() => {}),
    takeFiles: () => false,
    localKinds: () => new Promise(() => {}),
    cancelAdding() {},
    openOriginal: () => new Promise(() => {}),
    revealItem: async () => ({ ok: false, reason: 'failed', message: '' }),
    pageAddress: (id) => `himind://page/${id}/`,
    liveAddress: (address) => address,
    wechatVideoAddress: (id, video) => `himind://files/wxvideo/${id}/${video}`,
    wechatVideo: () => new Promise(() => {}),
    pageImage: () => null,
    preview: false,
    later: false,
    kb: {
      read: async () => ({ ok: false, reason: 'failed', message: '' }),
      entry: async () => ({ ok: false, reason: 'failed', message: '' }),
      createDir: async () => ({ ok: false, reason: 'failed', message: '' }),
      orderDirs: async () => ({ ok: false, reason: 'failed', message: '' }),
      judge: async () => ({ ok: false, reason: 'failed', message: '' }),
      compile: async () => ({ ok: false, reason: 'failed', message: '' }),
      add: async () => ({ ok: false, reason: 'failed', message: '' }),
    },
    filing: {} as Shell['filing'],
    tasks: async () => ({ ok: false, reason: 'failed', message: '' }),
    retry: async () => ({ ok: false, reason: 'failed', message: '' }),
    deleteComments: () => new Promise(() => {}),
    translate: () => new Promise(() => {}),
    downloadVideo: () => new Promise(() => {}),
    transcribe: {
      settings: () => new Promise(() => {}),
      save: () => new Promise(() => {}),
      test: () => new Promise(() => {}),
      start: () => new Promise(() => {}),
      startMany: () => new Promise(() => {}),
      translate: () => new Promise(() => {}),
      tidy: () => new Promise(() => {}),
      onSaved: () => () => {},
      tools: () => new Promise(() => {}),
      toolsAct: () => new Promise(() => {}),
    },
    mark: () => new Promise(() => {}),
    tallies: () => new Promise(() => {}),
    categories: {
      list: () => new Promise(() => {}), create: () => new Promise(() => {}), rename: () => new Promise(() => {}), setIcon: () => new Promise(() => {}),
      setNote: () => new Promise(() => {}),
      remove: () => new Promise(() => {}), order: () => new Promise(() => {}), move: () => new Promise(() => {}), file: () => new Promise(() => {}),
    },
    authors: { list: () => new Promise(() => {}), profile: () => new Promise(() => {}), pin: () => new Promise(() => {}) },
    trash: () => new Promise(() => {}),
    purge: () => new Promise(() => {}),
    undo: () => new Promise(() => {}),
    subscribe: (listener) => {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    onShow: () => () => {},
    reportControls: () => {},
    placeTraffic: () => {},
    reportMenu: () => {},
    openLink: () => {},
    openLoginItems: () => {},
    contentPaths: () => new Promise(() => {}),
    savedArticle: () => new Promise(() => {}),
    copyText: () => {},
    saveImage: () => new Promise(() => {}),
    revealSaved: () => new Promise(() => {}),
    mediaFiles: { state: () => new Promise(() => {}), download: () => new Promise(() => {}), remove: () => new Promise(() => {}) },
  };
  return {
    shell,
    asked,
    /** 回最早那个还没回的请求，等列表拿到 */
    answer: async (result: Result<unknown>) => {
      pending.shift()?.(result);
      await new Promise((resolve) => setTimeout(resolve, 0));
    },
    say: (event: ShellEvent) => listeners.forEach((listener) => listener(event)),
    listeners,
  };
}

/** 第 id 条：编号越大存得越晚 */
export const item = (id: number, lead = `第 ${id} 条`): Item => ({ id, source: 'x', url: '', authorId: 'a', authorHandle: 'a', authorName: 'a', avatar: null, lead, media: [], stats: null, needsCompletion: false, read: false, starred: false, trashed: false, categories: [], savedAt: new Date(id * 1000), publishedAt: new Date(0) });
export const page = (ids: number[], start = 0, total = ids.length) => ({ ok: true as const, value: { items: ids.map((id) => item(id)), start, total } });
export const ids = (feed: ReturnType<typeof createTimeFeed>) => feed.snapshot().items.map((one) => one.id);
export const newest = { page: { source: 'x', limit: WINDOW } };
