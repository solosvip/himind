// 「更换图片」要的一份（提示词第 13 张）：一条提示词能换成哪几张，照后台的 app/Sources/Shared/PromptAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。
import { isCount, isFields } from './protocol';

export const PROMPT_PICTURES_PATH = '/v1/prompts/pictures';

/** 拼图上的一格是整张的哪一块，照整张的宽高数 */
export interface PictureTile {
  x: number;
  y: number;
  width: number;
  height: number;
}

/** 能换成的一张：整张图、拼图上的一格，或者一段视频 */
export interface PictureChoice {
  /** 原网站的地址：换的时候照它说是哪张 */
  url: string;
  tile: PictureTile | null;
  /** 是视频，src 是它的封面 */
  film: boolean;
  /** 视频没有封面，src 是它自己 */
  bare: boolean;
  src: string;
  /** 整张多大：一格从整张上裁出来画 */
  width: number;
  height: number;
  /** 墙上现在露着的就是它 */
  current: boolean;
}

export interface PromptPictures {
  /** 照原文的先后；一张拼图先是一格格，再是整张 */
  choices: PictureChoice[];
  /** 另有几张没下载到电脑上，没列 */
  missing: number;
}

const size = (value: unknown): value is number => isCount(value) && value > 0;

function parseTile(raw: unknown): PictureTile | null {
  if (!isFields(raw)) return null;
  const { x, y, width, height } = raw;
  return isCount(x) && isCount(y) && size(width) && size(height) ? { x, y, width, height } : null;
}

function parseChoice(raw: unknown): PictureChoice | null {
  if (!isFields(raw)) return null;
  const { url, src, width, height } = raw, tile = raw.tile === undefined ? null : parseTile(raw.tile);
  if (typeof url !== 'string' || typeof src !== 'string' || !src || !size(width) || !size(height) || (raw.tile !== undefined && !tile)) return null;
  return { url, tile, film: raw.film === true, bare: raw.bare === true, src, width, height, current: raw.current === true };
}

/** 有一张读不懂就整个算读不懂 */
export function parsePictures(body: unknown): PromptPictures | null {
  if (!isFields(body) || !Array.isArray(body.choices)) return null;
  const choices = body.choices.map(parseChoice), { missing = 0 } = body;
  return choices.every((one) => one !== null) && isCount(missing) ? { choices, missing } : null;
}
