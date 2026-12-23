// 导出整条收藏用的路和回话的格式（媒体下载第 04 张），照后台的 app/Sources/Shared/ExportAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。
// 收藏菜单里「导出」下的三样：先问外框导出放哪（place，下载与导出「导出放哪」），再叫后台开始导；后台一条条导，网页隔一会儿问一次导到哪了。
// 每条导成那个文件夹下的一个文件夹（重名加「 2」），本地有的拷、没有的从原网站下，收藏本身不改；拿不到的数在 missing 里。
// 导好的在访达里显示：外框只认这次 place 给过的导出文件夹里面的。字段名在线上用下划线；有一处读不懂就整个算读不懂。
// place 是外框自己的事（弹面板、看文件夹还在不在），不经后台：设置里不问的照记着的文件夹，找不到了退回「下载」；问的弹面板。
// 导出一个视频的一档（下载与导出第 04 张）也是这几条路：format 是 video，带上 video（哪个视频、哪一档、导成什么名字），导成一个 MP4。
// 导的里面有 YouTube 视频（YouTube这条线第 09 张）、YouTube 工具还没下好时，开始回 412（桥认成 reason tools），答应了带 tools 再开始一回；
// 现下的时候 step 写在下什么（tools 先下工具、video 下视频）、到几成。
import { isCount, isFields, type Outgoing } from './protocol';
import { parseSaved } from './saveProtocol';
import type { Result } from './shell';

export const EXPORT_PATH = '/v1/exports';
export const EXPORT_START_PATH = '/v1/exports/start';
export const EXPORT_CANCEL_PATH = '/v1/exports/cancel';
export const EXPORT_PATHS = [EXPORT_PATH, EXPORT_START_PATH, EXPORT_CANCEL_PATH];

/** 只要图片视频、一个 MD 加图片视频、一个 HTML 加图片视频；一个视频的一档 */
export const EXPORT_FORMATS = ['media', 'markdown', 'html', 'video'] as const;
export type ExportFormat = (typeof EXPORT_FORMATS)[number];
/** 整条收藏能导成的三样（菜单「导出」下的） */
export type ItemExportFormat = Exclude<ExportFormat, 'video'>;
export const EXPORT_PHASES = ['idle', 'running', 'done', 'cancelled'] as const;
export type ExportPhase = (typeof EXPORT_PHASES)[number];

export interface ExportState {
  phase: ExportPhase;
  /** 没导过是 null */
  format: ExportFormat | null;
  /** 导到的那个文件夹（选的那个） */
  folder: string | null;
  /** 一共几条、已经过了几条（导好的加没导成的） */
  total: number;
  done: number;
  /** 原网站已经拿不到的图片视频几个 */
  missing: number;
  /** 导好的每条的文件夹；导一个视频的是那个 MP4 */
  saved: string[];
  /** 哪几条没导成、为什么 */
  failures: string[];
  /** 正在现下的那一样和到几成（0～1）；没在下是 null */
  step: ExportStep | null;
}

export const EXPORT_STEPS = ['tools', 'video', 'convert'] as const;
/** 导一条时现下的：先下 YouTube 工具（tools）、下 YouTube 视频（video）、挑了 1080p 以上的转格式（convert，YouTube这条线第 10 张） */
export interface ExportStep {
  what: (typeof EXPORT_STEPS)[number];
  progress: number;
}

/** 导出一个视频的一档：视频/ 里的文件名、几 p、导成的名字（不带 .mp4，重名的后台加「 2」） */
export interface ExportVideo {
  file: string;
  lines: number;
  name: string;
}

/** 为什么问导出放哪：整条收藏、一张图或一个视频、设置里点「其他文件夹」换一个文件夹（这个一定弹面板） */
export type ExportPurpose = Extract<Outgoing, { type: 'place' }>['for'];

/** 问外框导出放哪时带上的：设置里选的每次询问没有、记着哪个文件夹（空字是「下载」） */
export interface PlaceAsk {
  purpose: ExportPurpose;
  ask: boolean;
  folder: string;
}

/** 导出到哪（外框回的）：downloads 是不是「下载」那个文件夹；fellBack 是设置里记着的找不到了（移动硬盘拔了），退回了「下载」 */
export interface ExportPlace {
  path: string;
  downloads: boolean;
  fellBack: boolean;
}

/** 导出（WindowShell.exports）：现在怎样、导出放哪、开始、取消、在访达里显示导好的 */
export interface ExportApi {
  state(): Promise<Result<ExportState>>;
  /** 导出放哪：点了取消是 null */
  place(how: PlaceAsk): Promise<Result<ExportPlace | null>>;
  /** format 是 video 时带上 video、ids 只写一条；tools 是用户答应了先下 YouTube 工具 */
  /** lines：现下的 YouTube 视频要几 p（「导出 ▸ 视频 ▸」下一级挑的，YouTube这条线第 10 张）；不写后台照 1080 */
  start(ids: readonly number[], format: ExportFormat, folder: string, video?: ExportVideo, tools?: boolean, lines?: number): Promise<Result<ExportState>>;
  cancel(): Promise<Result<ExportState>>;
  /** path 是导好的那条的文件夹、导好的视频，或选的导出文件夹 */
  reveal(path: string): Promise<Result<{ path: string }>>;
}

type Reply = { status: number; body: unknown };

/** 桥给的：要后台的、发一条要外框回话的消息、把回话读成结果 */
export interface ExportWire {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  send<T>(method: 'PUT' | 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  ask(message: (id: number) => Outgoing): Promise<Reply>;
  read<T>(path: string, reply: Reply, parse: (body: unknown) => T | null, what: string): Result<T>;
}

export function exportApi({ get, send, ask, read }: ExportWire): ExportApi {
  return {
    state: () => get(EXPORT_PATH, [], parseExport, '导出'),
    async place(how) {
      const reply = await ask((id) => ({ type: 'place', id, for: how.purpose, ask: how.ask, folder: how.folder }));
      const placed = read('place', reply, parsePlaced, '导出位置');
      return placed.ok ? { ok: true, value: placed.value.place } : placed;
    },
    start: (ids, format, folder, video, tools, lines) =>
      send(
        'POST',
        EXPORT_START_PATH,
        { ids, format, folder, ...(video ? { video } : {}), ...(tools ? { tools: true } : {}), ...(lines ? { lines } : {}) },
        parseExport,
        '导出',
      ),
    cancel: () => send('POST', EXPORT_CANCEL_PATH, {}, parseExport, '导出'),
    reveal: async (path) => read('reveal', await ask((id) => ({ type: 'reveal', id, what: 'exported', path })), parseSaved, '导出位置'),
  };
}

/** 外框回的导出放哪（样例 placed）：点了取消 path 是 null；读不懂是 null */
export function parsePlaced(body: unknown): { place: ExportPlace | null } | null {
  if (!isFields(body)) return null;
  if (body.path === null) return { place: null };
  const { path, downloads, fell_back: fellBack } = body;
  if (typeof path !== 'string' || !path.startsWith('/') || typeof downloads !== 'boolean' || typeof fellBack !== 'boolean') return null;
  return { place: { path, downloads, fellBack } };
}

/** 一串不空的字：导好的文件夹路径、没导成的原因 */
const texts = (value: unknown): value is string[] => Array.isArray(value) && value.every((one) => typeof one === 'string' && one.length > 0);

export function parseExport(body: unknown): ExportState | null {
  if (!isFields(body)) return null;
  const phase = EXPORT_PHASES.find((one) => one === body.phase);
  const { total, done, missing, saved, failures } = body;
  if (!phase || ![total, done, missing].every(isCount) || !texts(saved) || !texts(failures)) return null;
  const format = body.format === undefined || body.format === null ? null : EXPORT_FORMATS.find((one) => one === body.format);
  const folder = body.folder === undefined || body.folder === null ? null : typeof body.folder === 'string' && body.folder.startsWith('/') ? body.folder : undefined;
  const step = parseStep(body.step);
  if (format === undefined || folder === undefined || step === undefined) return null;
  return { phase, format, folder, total: total as number, done: done as number, missing: missing as number, saved, failures, step };
}

/** 没写是 null；写了读不懂是 undefined（整个不认） */
function parseStep(raw: unknown): ExportStep | null | undefined {
  if (raw === undefined || raw === null) return null;
  if (!isFields(raw)) return undefined;
  const what = EXPORT_STEPS.find((one) => one === raw.what);
  const progress = raw.progress;
  return what && typeof progress === 'number' && progress >= 0 && progress <= 1 ? { what, progress } : undefined;
}
