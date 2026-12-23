// 假外框收拖进来的文件（电脑上的文件第 01 张）：现在能收哪几种照后台的登记表来，收的样子和外框一样（LocalImport.swift）。
// 现在收视频、图片、PDF、MD、Word、TXT（照正式版看和照以后的样子看一样：这几种都接上了）。
import type { LocalKind } from '../localFilesProtocol';
import type { WireItem } from '../protocol';
import type { Note } from '../noteProtocol';
import type { TakeFile } from '../transport';
import { fakeDroppedImage } from './fakeImages';
import type { FakeMedia } from './fakeMedia';
import { FILE_IDS } from './prototypeMedia';

const video: LocalKind = { source: 'video', label: '视频', name: '视频', extensions: ['avi', 'm4v', 'mkv', 'mov', 'mp4', 'webm'] };
const image: LocalKind = { source: 'image', label: '图片', name: '图片', extensions: ['avif', 'gif', 'heic', 'jpeg', 'jpg', 'png', 'webp'] };
const pdf: LocalKind = { source: 'file', label: '文件', name: 'PDF', extensions: ['pdf'] };
const md: LocalKind = { source: 'file', label: '文件', name: 'MD', extensions: ['markdown', 'md'] };
const word: LocalKind = { source: 'file', label: '文件', name: 'Word', extensions: ['docx'] };
const txt: LocalKind = { source: 'file', label: '文件', name: 'TXT', extensions: ['txt'] };

const FAKE_KINDS: LocalKind[] = [video, image, pdf, md, word, txt];
/** 和后台的 LocalFileRoutes.hints 一样 */
const FAKE_HINTS: Record<string, string> = { doc: '不支持旧版 .doc 格式，请用 Word 另存为 .docx 后重新添加' };

export type FakeDropped = TakeFile & { kind: 'video' | 'pdf' | 'md' };
type Sorted = TakeFile & { kind: FakeDropped['kind'] | 'image' };

/** 问「现在收哪几种」回的 */
export const fakeKindsReply = () => ({ staging: '/假的暂存处', kinds: FAKE_KINDS, hints: FAKE_HINTS });

/** 分成收得了的（带哪一类）和收不了的文件名 */
function sortDropped(files: readonly TakeFile[], kinds: readonly LocalKind[]) {
  const taken: Sorted[] = [];
  const unsupported: string[] = [];
  const hints = new Set<string>();
  for (const one of files) {
    const ext = one.file.name.split('.').pop()?.toLowerCase() ?? '';
    const kind = kinds.find((each) => each.extensions.includes(ext));
    if (kind) taken.push({ ...one, kind: kind.name === '视频' ? 'video' : kind.name === '图片' ? 'image' : kind.name === 'PDF' ? 'pdf' : 'md' });
    else if (FAKE_HINTS[ext]) hints.add(FAKE_HINTS[ext]);
    else unsupported.push(one.file.name);
  }
  return { taken, unsupported, hints: [...hints], accepts: kinds.map((kind) => kind.name) };
}

export interface FakeImport {
  controls: { online: boolean; items: WireItem[] };
  media: FakeMedia;
  /** 图片点开是图文那一页，把它那一份详情记上 */
  putNote(note: Note): void;
  deliver(message: unknown): void;
}

/** 拖进窗口的文件：照收进来的样子编几条放在最前面，说有新的了、收完了；视频的时长读出来以后再说这一条变了 */
export function fakeImport({ controls, media, putNote, deliver }: FakeImport) {
  /** 拖进来的文件编号从这里往后排 */
  let last = FILE_IDS + 900_000;
  return async (files: TakeFile[]) => {
    const now = new Date();
    const { taken: sorted, unsupported, hints, accepts } = sortDropped(files, FAKE_KINDS);
    const report = (added: WireItem[], failed: { name: string; reason: string }[]) =>
      deliver({
        type: 'added',
        added: added.map((one, k) => ({ id: one.id, source: one.source, name: sorted[k]!.file.name })),
        existed: [],
        failed,
        unsupported,
        hints,
        cancelled: false,
        accepts,
      });
    if (!controls.online) return void report([], sorted.map((one) => ({ name: one.file.name, reason: '无法连接后台' })));
    const taken = await Promise.all(
      sorted.map(async (one) => {
        const id = ++last;
        if (one.kind === 'image') {
          const { item, note } = await fakeDroppedImage(one.file, id, now);
          putNote(note);
          return item;
        }
        return media.take({ ...one, kind: one.kind }, id, now, (patch) => {
          controls.items = controls.items.map((item) => (item.id === id ? patch(item) : item));
          if (controls.online) deliver({ type: 'changed', ids: [id] });
        });
      }),
    );
    controls.items = [...taken, ...controls.items];
    deliver({ type: 'changed', ids: taken.map((one) => one.id) });
    report(taken, []);
  };
}
