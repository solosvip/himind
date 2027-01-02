// 一张图里认出来的字（图片识别）：跟着详情里那张图走，和视频的文字稿跟着视频一样。没认过的那张没有这一项。
// 叫后台去认：正文是收藏编号、图片/ 里的文件名；认到哪了跟着详情变，一张认好说一声这一条变了。
import { isFields } from './protocol';

export const PICTURE_READ_PATH = '/v1/items/pictures/read';
export const pictureReadBody = (id: number, files: readonly string[]) => ({ id, files });

const STATES = ['reading', 'done', 'failed'] as const;

export interface PictureWords {
  /** reading 排着、在认；done 认好了，text 空的是图上没有字；failed 没认成，再点一回 */
  state: (typeof STATES)[number];
  text: string;
}

export function parsePictureWords(raw: unknown): PictureWords | null {
  if (!isFields(raw)) return null;
  const state = STATES.find((one) => one === raw.state), text = raw.text ?? '';
  return state && typeof text === 'string' ? { state, text } : null;
}

/** 排上了几张 */
export const parsePicturesQueued = (body: unknown): number | null => (isFields(body) && typeof body.queued === 'number' ? body.queued : null);
