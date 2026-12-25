// 假外框里的单独下载、删除（下载与导出第 03 张，照后台 app/Sources/Agent/Window/MediaRoutes.swift 的样子回）：记在内存里，刷新复原。
// 整条、几条的：一条里有几张图、几个视频照列表那几张数，缩略图是本机的算存好了，原网站的算没下，拿不到的算原网站没有了。
// 一个文件的（带 file，看大图、图上和视频上的右键）：起先照这一条详情里那个文件写的样子，动过的记下来，回详情时也照它改（dress），
// 看大图、右键菜单和详情对得上。详情里不写的（公众号原版里的视频，第 23 张）：放的时候说了叫什么（假的公众号视频 file）的，当没下的视频认。
// 下载：没下的、没下成的排上（waiting），过一会儿算下完；fail 写了几个，最后那几个算没下成。删除：存好的、排着的改回没下，记撤销。
// 检查看「正在下载」那一下时先停住、看完放开（pace.ts 的 mediaFiles）。
// 检查经 window.__fakeShell.mediaFiles 摆布、看问了哪几条（asked）。
// askTools 摆成 true 是下载工具还没下过（哔哩哔哩这条线第 06 张）：下载没带 tools 的回 412、不开始，带了就开始、以后不再问。
// 有导出时才现下的 YouTube 视频时带上 converter（这台 Mac 找不找得到 ffmpeg，YouTube这条线第 10 张），照 controls.converter 说，起先 true。
import { MEDIA_DOWNLOAD_PATH, MEDIA_REMOVE_PATH, MEDIA_STATE_PATH, type FileCounts, type MediaFiles } from '../mediaFilesProtocol';
import type { WireItem } from '../protocol';
import { BILI_TOOLS_NEED, YOUTUBE_TOOLS_NEED_STATUS } from '../youtubeToolsProtocol';
import type { FakeReply } from './fakePages';
import { later } from './pace';
import type { FakeState } from './fakeUndo';

/** 一个文件怎样：和详情里写的一样 */
type OneState = 'done' | 'pending' | 'failed' | 'remote' | 'gone';

export interface FakeMediaFilesControls {
  /** 下完时几个算没下成 */
  fail: number;
  /** 没下成的原因（null 是不说） */
  reason: string | null;
  /** 下载工具还没下过：下载没带 tools 的回 412 */
  askTools: boolean;
  /** 在下的视频下到百分之几（哔哩哔哩这条线第 07 张）；null 是还不知道 */
  progress: number | null;
  /** 收到的：哪条路、哪几条、哪个文件，答应了先下工具的带 tools */
  asked: { path: string; ids: number[]; file?: string; tools?: true }[];
  /** 现在每条怎样（检查直接看、也能直接摆） */
  states: Map<number, MediaFiles>;
  /** 动过的单个文件现在怎样，键是「收藏编号/文件名」 */
  files: Map<string, OneState>;
  /** 有 YouTube 视频时说这台 Mac 能不能转格式（能挑 1440p、2160p） */
  converter: boolean;
}

/** 详情里不写、放的时候说了叫什么的视频（假的公众号视频那边的 file）：这条收藏里有没有这个 */
type Spoken = (id: number, file: string) => boolean;

interface Wiring {
  items(): WireItem[];
  changed(ids: number[]): void;
  recordUndo(custom: (now: FakeState) => { items: WireItem[]; changed: number[] }): number;
  /** 这一条的详情（回给窗口的那样）；没有是 null */
  detail(id: number): unknown;
}

const zero = (): FileCounts => ({ done: 0, waiting: 0, failed: 0, remote: 0, gone: 0, exportOnly: 0 });
/** 回给网页的照后台的写法（字段名下划线） */
const onWire = ({ exportOnly, ...rest }: FileCounts) => ({ ...rest, export_only: exportOnly });
const wire = (one: MediaFiles, reason: string | null) => ({
  images: onWire(one.images), videos: onWire(one.videos), ...(reason && one.images.failed + one.videos.failed > 0 ? { reason } : {}),
});
const copy = (one: MediaFiles): MediaFiles => ({ images: { ...one.images }, videos: { ...one.videos } });
/** 删掉的一个文件算多大 */
const FILE_BYTES = 1_468_006;
const COLUMN: Record<OneState, keyof FileCounts> = { done: 'done', pending: 'waiting', failed: 'failed', remote: 'remote', gone: 'gone' };

function initial(item: WireItem | undefined): MediaFiles {
  const files = { images: zero(), videos: zero() };
  // YouTube 的缩略图是封面（不算），视频不下进资料库、导出时才现下（YouTube这条线第 09 张）
  if (item?.source === 'youtube') return { images: files.images, videos: { ...files.videos, exportOnly: 1 } };
  for (const one of item?.media ?? []) {
    const counts = one.kind === 'video' ? files.videos : files.images;
    if (one.thumb === null) counts.gone += 1;
    else if (one.thumb.startsWith('himind://')) counts.done += 1;
    else counts.remote += 1;
  }
  return files;
}

const sum = (all: MediaFiles[]) =>
  all.reduce<MediaFiles>((total, one) => {
    for (const kind of ['images', 'videos'] as const)
      for (const key of Object.keys(total[kind]) as (keyof FileCounts)[]) total[kind][key] += one[kind][key];
    return total;
  }, { images: zero(), videos: zero() });

/** 详情里写着文件名和样子的每一个（图、动图、视频封面是 medium，视频本身在 medium.video 里，没写 kind） */
/** progress、play、clip（下好以后放哪个地址，只有假数据里有）是视频详情的 */
type Listed = { file: string; state: OneState; kind?: string; error?: string; progress?: number; play?: string; clip?: string };
function eachFile(node: unknown, visit: (one: Listed) => void) {
  if (Array.isArray(node)) return node.forEach((one) => eachFile(one, visit));
  if (node === null || typeof node !== 'object') return;
  const one = node as Partial<Listed>;
  if (typeof one.file === 'string' && typeof one.state === 'string') visit(one as Listed);
  for (const value of Object.values(node)) eachFile(value, visit);
}

export function fakeMediaFiles(wiring: Wiring, spoken: Spoken = () => false) {
  const controls: FakeMediaFilesControls = {
    fail: 0, reason: null, askTools: false, progress: null, asked: [], states: new Map(), files: new Map(), converter: true,
  };

  const stateOf = (id: number) => {
    let state = controls.states.get(id);
    if (!state) controls.states.set(id, (state = initial(wiring.items().find((item) => item.id === id))));
    return state;
  };

  /** 排着的下完：最后 fail 个算没下成 */
  function finish(ids: number[]) {
    let failing = controls.fail;
    for (const id of [...ids].reverse())
      for (const kind of ['videos', 'images'] as const) {
        const counts = stateOf(id)[kind];
        const failed = Math.min(failing, counts.waiting);
        failing -= failed;
        counts.failed += failed;
        counts.done += counts.waiting - failed;
        counts.waiting = 0;
      }
    wiring.changed(ids);
  }

  function download(ids: number[]) {
    for (const id of ids)
      for (const counts of Object.values(stateOf(id))) {
        counts.waiting += counts.remote + counts.failed;
        counts.remote = counts.failed = 0;
      }
    later('mediaFiles', () => finish(ids));
  }

  /** 里面有 Instagram 的（原地址几天就失效）：后台带上这一句 */
  const expiring = (ids: number[]) => (wiring.items().some((item) => ids.includes(item.id) && item.source === 'ins') ? { expires: true } : {});

  function remove(ids: number[]): FakeReply {
    const before = new Map(ids.map((id) => [id, copy(stateOf(id))]));
    let files = 0;
    for (const id of ids)
      for (const counts of Object.values(stateOf(id))) {
        files += counts.done;
        counts.remote += counts.done + counts.waiting;
        counts.done = counts.waiting = 0;
      }
    if (files === 0) return { status: 200, body: { files: 0, bytes: 0 } };
    wiring.changed(ids);
    const undo = wiring.recordUndo((now) => {
      for (const [id, state] of before) controls.states.set(id, state);
      return { items: now.items, changed: ids };
    });
    return { status: 200, body: { files, bytes: files * FILE_BYTES, ...expiring(ids), undo } };
  }

  // —— 一个文件的
  /** 详情里这个文件是什么、写着什么样子；详情里没有是 null */
  function listed(id: number, file: string): Listed | null {
    let found: Listed | null = null;
    eachFile(wiring.detail(id), (one) => {
      if (one.file === file && !found) found = one;
    });
    return found ?? (spoken(id, file) ? { file, state: 'remote', kind: 'video' } : null);
  }

  /** 这个文件现在怎样（假的公众号视频回话里说的）；认不出算没下 */
  const oneState = (id: number, file: string): OneState => controls.files.get(`${id}/${file}`) ?? listed(id, file)?.state ?? 'remote';

  function oneAnswer(path: string, id: number, file: string): FakeReply {
    const found = listed(id, file);
    if (!found) return { status: 404, body: { error: `此收藏中没有此文件：${file}` } };
    const key = `${id}/${file}`;
    const now = controls.files.get(key) ?? found.state;
    const put = (state: OneState) => {
      controls.files.set(key, state);
      wiring.changed([id]);
    };
    if (path === MEDIA_DOWNLOAD_PATH && (now === 'remote' || now === 'failed')) {
      put('pending');
      later('mediaFiles', () => put(controls.fail > 0 ? 'failed' : 'done'));
    }
    if (path === MEDIA_REMOVE_PATH) {
      if (now !== 'done' && now !== 'pending') return { status: 200, body: { files: 0, bytes: 0 } };
      put('remote');
      const undo = wiring.recordUndo((state) => {
        controls.files.set(key, now);
        return { items: state.items, changed: [id] };
      });
      return { status: 200, body: { files: 1, bytes: FILE_BYTES, ...expiring([id]), undo } };
    }
    const counts = { images: zero(), videos: zero() };
    counts[found.kind === 'image' || found.kind === 'clip' ? 'images' : 'videos'][COLUMN[controls.files.get(key) ?? now]] = 1;
    return { status: 200, body: wire(counts, controls.reason) };
  }

  function answer(method: string, path: string, body: string | undefined): FakeReply | null {
    if (![MEDIA_STATE_PATH, MEDIA_DOWNLOAD_PATH, MEDIA_REMOVE_PATH].includes(path)) return null;
    if (method !== 'POST') return { status: 405, body: { error: `${path} 只收 POST` } };
    const { ids, file, tools } = JSON.parse(body ?? '{}') as { ids?: number[]; file?: string; tools?: boolean };
    if (!Array.isArray(ids) || ids.length === 0) return { status: 400, body: { error: 'ids 要 1～500 个收藏的编号' } };
    controls.asked.push({ path, ids, ...(file === undefined ? {} : { file }), ...(tools ? { tools } : {}) });
    if (path === MEDIA_DOWNLOAD_PATH && controls.askTools) {
      if (!tools) return { status: YOUTUBE_TOOLS_NEED_STATUS, body: { error: BILI_TOOLS_NEED } };
      controls.askTools = false;
    }
    if (file !== undefined) return oneAnswer(path, ids[0]!, file);
    if (path === MEDIA_REMOVE_PATH) return remove(ids);
    if (path === MEDIA_DOWNLOAD_PATH) download(ids);
    const total = sum(ids.map(stateOf));
    return { status: 200, body: { ...wire(total, controls.reason), ...(total.videos.exportOnly > 0 ? { converter: controls.converter } : {}) } };
  }

  /** 回详情时照动过的文件改它们的样子（不动原来那份：setDetail 编的那份下回照旧） */
  function dress(reply: FakeReply | null): FakeReply | null {
    const id = (reply?.body as { id?: unknown } | undefined)?.id;
    if (!reply || reply.status !== 200 || typeof id !== 'number') return reply;
    if (![...controls.files.keys()].some((key) => key.startsWith(`${id}/`))) return reply;
    const body = structuredClone(reply.body);
    eachFile(body, (one) => {
      one.state = controls.files.get(`${id}/${one.file}`) ?? one.state;
      if (one.state === 'failed' && controls.reason) one.error = controls.reason;
      if (one.state === 'pending' && controls.progress !== null) one.progress = controls.progress;
      if (one.clip) one.play = one.state === 'done' ? one.clip : '';
    });
    return { ...reply, body };
  }

  return { controls, answer, dress, oneState };
}
