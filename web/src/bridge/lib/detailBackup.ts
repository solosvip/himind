// 详情里只在备份里的图片、视频（备份整理第 10 张，后台的 ItemDetail.Backup，app/Sources/Shared/DetailBackup.swift）：
// 详情里那几处的替换图上、右键菜单里有「从备份恢复」；点了照整理备份的「决定」（tidyProtocol.ts）把这一条的都定成恢复。
// 样例在 app/Tests/Samples/WindowMessages.json 的 detail.backup。
import { isFields } from './protocol';

export interface DetailBackup {
  /** 恢复时交给整理备份的「决定」：收藏文件夹、有哪几类（only 在 himind 里删的、broken 本机丢了坏了的） */
  folder: string;
  kinds: ('only' | 'broken')[];
  /** 图片/ 里的文件名（视频封面也在这里）、视频/ 里的文件名 */
  images: string[];
  videos: string[];
  /** 普通网页的原版里只在备份里的那几样，原版/ 里的文件名（网页这条线第 06 张）；没有不带 */
  pages?: string[];
  /** 电脑上拖进来的原件只在备份里（丢了、坏了）；不是不带 */
  original?: boolean;
  /** 那份原件还在、但坏了 */
  damaged?: boolean;
  /** 在哪几个备份位置（编号）；空的是删了还没备份过一回：哪个位置都可能有 */
  places: string[];
  /** 都定了恢复（整理备份里、详情里点的），还没取回来 */
  restoring: boolean;
  /** 定了恢复、没做成的原因 */
  problem: string | null;
}

const KINDS = ['only', 'broken'] as const;
const texts = (value: unknown): value is string[] => Array.isArray(value) && value.every((one) => typeof one === 'string');

/** 读不懂是 null（详情照旧画，只是没有「从备份恢复」） */
export function parseDetailBackup(raw: unknown): DetailBackup | null {
  if (!isFields(raw) || typeof raw.folder !== 'string' || !texts(raw.images) || !texts(raw.videos) || !texts(raw.places)) return null;
  if (!Array.isArray(raw.kinds) || typeof raw.restoring !== 'boolean') return null;
  const kinds = raw.kinds.map((one) => KINDS.find((kind) => kind === one));
  const problem = raw.problem === undefined ? null : raw.problem;
  const pages = raw.pages === undefined ? [] : raw.pages;
  if (kinds.some((one) => one === undefined) || (problem !== null && typeof problem !== 'string') || !texts(pages)) return null;
  return {
    folder: raw.folder,
    kinds: kinds as DetailBackup['kinds'],
    images: raw.images,
    videos: raw.videos,
    ...(pages.length > 0 ? { pages } : {}),
    ...(raw.original === true ? { original: true } : {}),
    ...(raw.damaged === true ? { damaged: true } : {}),
    places: raw.places,
    restoring: raw.restoring,
    problem,
  };
}
