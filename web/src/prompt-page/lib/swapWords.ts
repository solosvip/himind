// 「更换图片」里的几句话（提示词第 13 张）：菜单里那一项叫什么，小面板里每一格读屏念什么、角上写什么，最底下那一句。
import type { PictureChoice, Prompt, PromptKind, PromptPictures } from '../../bridge';
import { filmOf } from './filmClip';
import { shotsOf } from './pictureRows';

/** 照墙上现在露着的说：是图、是视频，还是空着 */
export function swapName(prompt: Prompt): string {
  if (prompt.kind !== 'video' && prompt.kind !== 'web') return shotsOf(prompt).length ? '更换图片' : '添加图片';
  if (!filmOf(prompt).clips.length) return '添加图片或视频';
  return prompt.media.some((one) => one.role === 'video' || one.role === 'cover') ? '更换视频' : '更换图片';
}

/** 读屏念的：第几张图（照原文数）、第几格 */
export function choiceNames(choices: readonly PictureChoice[]): string[] {
  const seen: Record<'图' | '视频', string[]> = { 图: [], 视频: [] }, tiles = new Map<string, number>();
  return choices.map(({ url, tile, film }) => {
    const what = film ? '视频' : '图', known = seen[what];
    if (!known.includes(url)) known.push(url);
    const name = `第 ${known.indexOf(url) + 1} ${film ? '段' : '张'}${what}`;
    if (tile) {
      tiles.set(url, (tiles.get(url) ?? 0) + 1);
      return `${name}的第 ${tiles.get(url)} 格`;
    }
    return tiles.has(url) ? `${name}，整张` : name;
  });
}

/** 角上写的：整张拼图、视频；平常的一张不写 */
export const markOf = ({ url, tile, film }: PictureChoice, choices: readonly PictureChoice[]): string | null =>
  film ? '视频' : !tile && choices.some((one) => one.url === url && one.tile) ? '整张' : null;

/** 最底下那一句：还有几张没下载、原文里没有；没什么要说的是 null */
export function swapNote({ choices: { length }, missing }: PromptPictures, kind: PromptKind): string | null {
  const films = kind === 'video' || kind === 'web', what = films ? '图片和视频' : '图片';
  if (!length) return missing ? `原文中的${what}未下载` : `原文中没有${what}`;
  if (missing) return films ? `另有 ${missing} 个文件未下载` : `另有 ${missing} 张未下载`;
  return length > 1 ? null : `原文中只有这一${films ? '个' : '张'}`;
}
