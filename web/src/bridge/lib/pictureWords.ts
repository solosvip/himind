// 图里的字（图片文字第 01 张）：一条收藏里各张图认到哪了、叫后台认几张，和后台的 PictureAPI（app/Sources/Shared/PictureAPI.swift）同一份格式。
// 认好一张，后台说一声这一条变了，再来要一遍。
import { isFields } from './protocol';

export const PICTURES_PATH = '/v1/items/pictures';
export const PICTURE_READ_PATH = '/v1/items/pictures/read';
export const pictureReadBody = (id: number, files: readonly string[]) => ({ id, files });

const STATES = ['reading', 'done', 'failed'] as const;

export interface ItemPicture {
  /** 图片/ 里的文件名 */
  file: string;
  /** 第几张，和 内容.md 里写的图几一样 */
  n: number;
  src: string | null;
  /** null 是没认过；reading 排着、在认；done 认好了，text 空的是图上没有字；failed 没认成，problem 写为什么 */
  state: (typeof STATES)[number] | null;
  text: string;
  problem: string | null;
}

const text = (raw: unknown): string | null => (typeof raw === 'string' ? raw : null);

export function parsePictures(body: unknown): ItemPicture[] | null {
  if (!isFields(body) || !Array.isArray(body.pictures)) return null;
  const pictures: ItemPicture[] = [];
  for (const raw of body.pictures) {
    if (!isFields(raw) || typeof raw.file !== 'string' || !raw.file || typeof raw.n !== 'number') return null;
    const state = STATES.find((one) => one === raw.state) ?? null;
    if (raw.state !== undefined && !state) return null;
    pictures.push({ file: raw.file, n: raw.n, src: text(raw.src), state, text: text(raw.text) ?? '', problem: text(raw.problem) });
  }
  return pictures;
}

/** 排上了几张 */
export const parsePicturesQueued = (body: unknown): number | null => (isFields(body) && typeof body.queued === 'number' ? body.queued : null);
