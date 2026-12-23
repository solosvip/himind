// 假外框里详情的「只在备份里」（备份整理第 10 张，照后台 app/Sources/Agent/Library/TidyRecords+Detail.swift 的样子回 detail.backup）。
// 检查经 __fakeShell.detailBackup(id, files) 摆：这一条的这几张图、几个视频只在备份里，同时在整理备份里记一行（fakeTidy.ts 的 items）。
// 定没定恢复、没成的原因照整理备份那边现算；那边取回来了（那一行没了），推文第一条里这几张换成存好的图、列表那一格也换，推送「这条变了」。
// 公众号的摆了也一样，带在「这一篇存下了什么」那一句里（dressArticle）；取回来了原版里那几张照原样显示（原版里的图本来就在）。
// 图文详情、视频详情（待定第 163 张）的回话也照它带上。
import type { WireItem } from '../protocol';
import type { FakeReply } from './fakePages';
import type { FakeTidyControls } from './fakeTidy';
import { picture } from './pictures';

/** 只在备份里的：images 是 图片/ 里的名字（视频封面也是），videos 是 视频/ 里的；kind 默认在 himind 里删的；places 是在哪个备份位置（编号）；
 *  links 是公众号原版里写着原地址的那几张（名字 → 原地址，后台的 SavedArticle.links） */
export interface FakeDetailBackupFiles {
  images: string[];
  videos?: string[];
  /** 普通网页原版里的那几样（原版/ 里的名字） */
  pages?: string[];
  kind?: 'only' | 'broken';
  places?: string[];
  links?: Record<string, string>;
}

interface Host {
  items(): WireItem[];
  setItems(items: WireItem[]): void;
  custom: Map<number, unknown>;
  tidy(): FakeTidyControls;
  changed(ids: number[]): void;
}

type Medium = { file?: string; state?: string; src?: string | null; error?: string; width: number; height: number };

export function fakeDetailBackup(host: Host) {
  const held = new Map<number, FakeDetailBackupFiles & { folder: string }>();

  function put(id: number, files: FakeDetailBackupFiles) {
    const item = host.items().find((one) => one.id === id);
    if (!item) return;
    const folder = `收藏/X/@${item.author_handle}/${id}`;
    held.set(id, { ...files, folder });
    const tidy = host.tidy();
    tidy.items = [
      ...tidy.items.filter((one) => one.folder !== folder),
      { kind: files.kind ?? 'only', folder, id, source: item.source, title: item.lead ?? '', images: files.images.length, videos: files.videos?.length ?? 0,
        whole: false, at: new Date().toISOString(), lost: true, places: files.places ?? [] },
    ];
    host.changed([id]);
  }

  function backupOf(id: number) {
    const one = held.get(id);
    const rows = one ? host.tidy().items.filter((row) => row.folder === one.folder && (row.kind === 'only' || row.kind === 'broken')) : [];
    if (!one || rows.length === 0) return undefined;
    const restoring = rows.every((row) => row.choice === 'restore');
    const problem = rows.find((row) => row.problem)?.problem;
    return { folder: one.folder, kinds: [...new Set(rows.map((row) => row.kind))], images: one.images, videos: one.videos ?? [], places: one.places ?? [],
      ...(one.pages ? { pages: one.pages } : {}), restoring, ...(restoring && problem ? { problem } : {}) };
  }

  /** 回详情时带上 */
  function dress(reply: FakeReply | null): FakeReply | null {
    if (!reply || reply.status !== 200) return reply;
    const body = reply.body as { id?: unknown };
    const backup = typeof body.id === 'number' ? backupOf(body.id) : undefined;
    return backup ? { ...reply, body: { ...body, backup } } : reply;
  }

  /** 回「这一篇存下了什么」时带上（公众号原版里只在备份里的图，待定第 154 张；后台也是放在这一句里回，公众号没有详情那一句） */
  function dressArticle(reply: FakeReply | null, params: URLSearchParams): FakeReply | null {
    if (!reply || reply.status !== 200) return reply;
    const id = Number(params.get('id'));
    const backup = backupOf(id);
    const links = held.get(id)?.links;
    return backup ? { ...reply, body: { ...(reply.body as object), backup, ...(links ? { links } : {}) } } : reply;
  }

  /** 整理备份那边动了这几个文件夹（定了、取回来了、没成）：取回来的换成存好的图，都推送一回 */
  function touched(folders: readonly string[]) {
    const ids: number[] = [];
    for (const [id, one] of held) {
      if (!folders.includes(one.folder)) continue;
      ids.push(id);
      if (host.tidy().items.some((row) => row.folder === one.folder)) continue;
      held.delete(id);
      restored(id, [...one.images, ...(one.videos ?? [])]);
    }
    if (ids.length) host.changed(ids);
  }

  function restored(id: number, names: string[]) {
    const detail = host.custom.get(id) as { root?: { media?: Medium[] } } | undefined;
    const media = detail?.root?.media;
    if (!detail?.root || !media) return;
    const back = new Set<number>();
    const next = media.map((one, n) => {
      if (!one.file || !names.includes(one.file)) return one;
      back.add(n);
      const { error: _, ...rest } = one;
      return { ...rest, state: 'done', src: picture(id + n, one.width, one.height) };
    });
    host.custom.set(id, { ...detail, root: { ...detail.root, media: next } });
    host.setItems(host.items().map((item) => (item.id !== id ? item : {
      ...item,
      media: item.media?.map((one, n) => (back.has(n) ? { ...one, thumb: picture(id + n, one.width, one.height), gone: false } : one)),
    })));
  }

  return { put, dress, dressArticle, touched };
}
