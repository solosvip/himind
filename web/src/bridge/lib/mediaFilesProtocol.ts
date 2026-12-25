// 单独下载、单独删除（下载与导出第 03 张；后台第 02 张做好的 app/Sources/Shared/MediaAPI.swift，样例在 app/Tests/Samples/WindowMessages.json）：
// 一条、几条，或者一条里的一个文件，下载到资料库、删除已下载的。不看设置「下载媒体」的开关；单独下载的后台记上记号，设置里整批删时默认跳过。
// 删除回撤销编号（Undoable），5 分钟内能撤（和别的一样走 Shell.undo）。字段名在线上用下划线；有一处读不懂整个算读不懂。
import { isCount, isFields } from './protocol';
import type { Result } from './shell';
import { undoable, type Undoable } from './trashProtocol';

export const MEDIA_STATE_PATH = '/v1/media/state';
export const MEDIA_DOWNLOAD_PATH = '/v1/media/download';
export const MEDIA_REMOVE_PATH = '/v1/media/remove';
export const MEDIA_FILE_PATHS = [MEDIA_STATE_PATH, MEDIA_DOWNLOAD_PATH, MEDIA_REMOVE_PATH];

/** 动哪几条；file 是只动这一条里的这个文件（详情给的文件名），写 file 时只能一条 */
export interface FileTarget {
  ids: readonly number[];
  file?: string;
}

/** 图片（含动图，不含视频封面）或视频各几个：存好的、排着和正在下的、没下成的、没下的、原网站已经没有了的；
 *  exportOnly 是不下进资料库、导出时才现下的（YouTube 的视频，YouTube这条线第 09 张）：菜单「导出」里算它，「下载」「删除已下载的」不算 */
export interface FileCounts {
  done: number;
  waiting: number;
  failed: number;
  remote: number;
  gone: number;
  exportOnly: number;
}

/** 这几条现在怎样；converter 是这台 Mac 上找得到转视频格式的 ffmpeg，导出时现下的 YouTube 视频能挑 1440p、2160p
 *  （YouTube这条线第 10 张；后台只在有这种视频时说，没说的是 false）；
 *  reason 是没下成的为什么没下成（几个原因不一样的是最多的那个），没有没下成的不写 */
export interface MediaFiles {
  images: FileCounts;
  videos: FileCounts;
  converter?: boolean;
  reason?: string;
}

/** 删掉了几个、占多大（视频封面算进大小，不算个数） */
export interface RemovedFiles {
  files: number;
  bytes: number;
  /** 里面有原地址几天就失效的来源的（Instagram这条线第 04 张）：删了过几天就看不到了，提示条照它说 */
  expires?: true;
}

/** 单独下载、删除（WindowShell.mediaFiles） */
export interface MediaFilesApi {
  state(target: FileTarget): Promise<Result<MediaFiles>>;
  /** 排上下载：一条的马上下，几条的慢慢下；回排上以后的样子。里面有哔哩哔哩的视频、下载工具还没下过：reason 是 tools，
   *  用户答应了带 tools 再点一回（哔哩哔哩这条线第 06 张） */
  download(target: FileTarget, tools?: boolean): Promise<Result<MediaFiles>>;
  remove(target: FileTarget): Promise<Result<Undoable<RemovedFiles>>>;
}

export interface MediaFilesWire {
  send<T>(method: 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
}

/** 正文：照这个先后写（样例和外框的检查认得一模一样的字） */
const body = ({ ids, file }: FileTarget) => (file === undefined ? { ids: [...ids] } : { ids: [...ids], file });

export function mediaFilesApi({ send }: MediaFilesWire): MediaFilesApi {
  return {
    state: (target) => send('POST', MEDIA_STATE_PATH, body(target), parseMediaFiles, '下载的情况'),
    download: (target, tools = false) => send('POST', MEDIA_DOWNLOAD_PATH, { ...body(target), ...(tools ? { tools } : {}) }, parseMediaFiles, '下载'),
    remove: (target) => send('POST', MEDIA_REMOVE_PATH, body(target), undoable(parseRemovedFiles), '删除已下载的'),
  };
}

function parseCounts(raw: unknown): FileCounts | null {
  if (!isFields(raw)) return null;
  const { done, waiting, failed, remote, gone, export_only: exportOnly } = raw;
  if (![done, waiting, failed, remote, gone, exportOnly].every(isCount)) return null;
  const [d, w, f, r, g, e] = [done, waiting, failed, remote, gone, exportOnly] as number[];
  return { done: d!, waiting: w!, failed: f!, remote: r!, gone: g!, exportOnly: e! };
}

export function parseMediaFiles(raw: unknown): MediaFiles | null {
  if (!isFields(raw)) return null;
  const images = parseCounts(raw.images);
  const videos = parseCounts(raw.videos);
  const { converter, reason } = raw;
  if (converter !== undefined && typeof converter !== 'boolean') return null;
  if (reason !== undefined && typeof reason !== 'string') return null;
  if (!images || !videos) return null;
  return { images, videos, ...(converter === undefined ? {} : { converter }), ...(reason ? { reason } : {}) };
}

export function parseRemovedFiles(raw: unknown): RemovedFiles | null {
  if (!isFields(raw) || !isCount(raw.files) || !isCount(raw.bytes)) return null;
  return { files: raw.files, bytes: raw.bytes, ...(raw.expires === true ? { expires: true } : {}) };
}
