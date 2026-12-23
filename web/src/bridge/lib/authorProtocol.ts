// 作者（第 1 段第 14 张工单）：后台的 app/Sources/Shared/AuthorAPI.swift。样例在 app/Tests/Samples/WindowMessages.json。
// 按账号（作者编号）认人：改了名的还是同一个；名字、@名字是最近存的那条的。作者页的列表、时间轴是 PageQuery 的 author（按发布时间排）。
import { isCount, isFields, parseTime } from './protocol';

export const AUTHORS_PATH = '/v1/authors';
export const PROFILE_PATH = '/v1/authors/profile';
export const PIN_PATH = '/v1/authors/pin';

export interface Author {
  /** 作者编号（X 是账号的数字编号） */
  id: string;
  name: string;
  /** 不带 @ */
  handle: string;
  /** 头像地址；还没下好是 null */
  avatar: string | null;
  /** 名字每个字（词）拼音的头一个字母，小写：作者目录里打首字母能找到 */
  initials: string;
  /** 作者目录里分在哪个字母下：A～Z，别的是 # */
  letter: string;
  /** 这个来源里存了他几条 */
  count: number;
  lastSaved: Date;
  pinned: boolean;
}

/** 作者页的资料卡 */
export interface Profile {
  author: Author;
  /** 简介；没写是 null */
  bio: string | null;
  /** 平台上他的主页 */
  url: string;
}

const LETTER = /^[A-Z#]$/;

export function parseAuthor(raw: unknown): Author | null {
  if (!isFields(raw)) return null;
  const { id, name, handle, initials, letter, count, pinned } = raw;
  const avatar = raw.avatar === undefined ? null : raw.avatar;
  const lastSaved = parseTime(raw.last_saved);
  if (typeof id !== 'string' || !id || typeof name !== 'string' || typeof handle !== 'string' || typeof initials !== 'string') return null;
  if (typeof letter !== 'string' || !LETTER.test(letter) || !isCount(count) || typeof pinned !== 'boolean' || !lastSaved) return null;
  if (avatar !== null && typeof avatar !== 'string') return null;
  return { id, name, handle, avatar, initials, letter, count, lastSaved, pinned };
}

/** 全部作者；有一个读不懂就整个算读不懂 */
export function parseAuthors(body: unknown): Author[] | null {
  if (!isFields(body) || !Array.isArray(body.authors)) return null;
  const all: Author[] = [];
  for (const raw of body.authors) {
    const one = parseAuthor(raw);
    if (!one) return null;
    all.push(one);
  }
  return all;
}

export function parseProfile(body: unknown): Profile | null {
  if (!isFields(body) || typeof body.url !== 'string') return null;
  const author = parseAuthor(body.author);
  const bio = body.bio === undefined ? null : body.bio;
  if (!author || (bio !== null && typeof bio !== 'string')) return null;
  return { author, bio, url: body.url };
}
