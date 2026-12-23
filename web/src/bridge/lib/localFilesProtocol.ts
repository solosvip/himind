// 电脑上的文件（第 01 张）：外框收拖进来的文件时告诉网页拷到哪、收了哪些（app/Sources/Shell/LocalImport.swift），
// 现在收哪几种问后台（app/Sources/Shared/LocalFilesAPI.swift）。样例在 app/Tests/Samples/WindowMessages.json。
import { isCount, isFields, isInteger, type Fields } from './guards';
import type { Result } from './shell';
import type { TakeFile, Transport } from './transport';

export const LOCAL_KINDS_PATH = '/v1/local-files/kinds';

/** 拖进窗口的文件，网页这边能做的三样（Shell 上的） */
export interface LocalFilesApi {
  /** 现在能收哪几种 */
  localKinds(): Promise<Result<LocalKind[]>>;
  /** 把松手给网页的文件交给假外框收（只有检查里的假外框收；正式版外框在系统那层自己接走，这里回假）。收完的消息是 added */
  takeFiles(files: TakeFile[]): boolean;
  /** 「取消添加」 */
  cancelAdding(): void;
  /** 用默认程序打开这一条收进来的原件（himind 放不了的视频格式）：只给编号，路径外框自己问后台 */
  openOriginal(id: number): Promise<Result<{ path: string }>>;
}

export interface LocalFilesWire {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what?: string): Promise<Result<T>>;
  transport: Transport;
  openOriginal: LocalFilesApi['openOriginal'];
}

export function localFilesApi({ get, transport, openOriginal }: LocalFilesWire): LocalFilesApi {
  return {
    localKinds: () => get(LOCAL_KINDS_PATH, [], parseLocalKinds, '能添加的文件类型'),
    takeFiles: (files) => {
      if (!transport.takeFiles) return false;
      void transport.takeFiles(files);
      return true;
    },
    cancelAdding: () => transport.post({ type: 'cancelAdding' }),
    openOriginal,
  };
}

/** 现在能收的一种：归哪一栏（source、label）、这种文件叫什么、哪些后缀 */
export interface LocalKind {
  source: string;
  label: string;
  name: string;
  extensions: string[];
}

/** 收进来（或之前收过）的一个文件 */
export interface AddedFile {
  id: number;
  source: string;
  name: string;
}

/** 正在收：收完了几个、一共几个、手上这个拷到几成（0…1）、它叫什么 */
export interface Adding {
  type: 'adding';
  done: number;
  total: number;
  progress: number;
  name: string;
}

/** 这一批收完了 */
export interface AddSummary {
  type: 'added';
  added: AddedFile[];
  /** 之前添加过的 */
  existed: AddedFile[];
  failed: { name: string; reason: string }[];
  /** 收不了的文件名 */
  unsupported: string[];
  /** 收不了、要单独说的几句话（老的 .doc），照后台写的说 */
  hints: string[];
  cancelled: boolean;
  /** 现在收哪几种（「视频」「PDF」…… 的叫法） */
  accepts: string[];
}

const isText = (value: unknown): value is string => typeof value === 'string';
const list = <T>(raw: unknown, one: (raw: unknown) => T | null): T[] | null => {
  if (!Array.isArray(raw)) return null;
  const parsed = raw.map(one);
  return parsed.every((value) => value !== null) ? (parsed as T[]) : null;
};

export function parseAdding(raw: Fields): Adding | null {
  const { done, total, progress, name } = raw;
  if (!isCount(done) || !isCount(total) || typeof progress !== 'number' || !isText(name)) return null;
  return { type: 'adding', done, total, progress: Math.min(1, Math.max(0, progress)), name };
}

const file = (raw: unknown): AddedFile | null =>
  isFields(raw) && isInteger(raw.id) && raw.id > 0 && isText(raw.source) && isText(raw.name) ? { id: raw.id, source: raw.source, name: raw.name } : null;
const failure = (raw: unknown) => (isFields(raw) && isText(raw.name) && isText(raw.reason) ? { name: raw.name, reason: raw.reason } : null);
const text = (raw: unknown) => (isText(raw) ? raw : null);

export function parseAdded(raw: Fields): AddSummary | null {
  const added = list(raw.added, file);
  const existed = list(raw.existed, file);
  const failed = list(raw.failed, failure);
  const unsupported = list(raw.unsupported, text);
  const hints = list(raw.hints, text);
  const accepts = list(raw.accepts, text);
  if (!added || !existed || !failed || !unsupported || !hints || !accepts || typeof raw.cancelled !== 'boolean') return null;
  return { type: 'added', added, existed, failed, unsupported, hints, cancelled: raw.cancelled, accepts };
}

export function parseLocalKinds(body: unknown): LocalKind[] | null {
  if (!isFields(body)) return null;
  return list(body.kinds, (raw) => {
    if (!isFields(raw) || !isText(raw.source) || !isText(raw.label) || !isText(raw.name)) return null;
    const extensions = list(raw.extensions, text);
    return extensions ? { source: raw.source, label: raw.label, name: raw.name, extensions } : null;
  });
}
