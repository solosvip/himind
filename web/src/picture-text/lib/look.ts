// 「图片文字」那一行写什么（纯函数）。
import type { ItemPicture } from '../../bridge';

const count = (text: string) => [...text.replace(/\s/g, '')].length;
export const hasWords = ({ state, text }: ItemPicture) => state === 'done' && text.trim() !== '';

export interface PicturesLook {
  /** 一颗胶囊：点了去认（read），或者展开、收起卡片（open）；在认时点不动（busy） */
  cap: { label: string; act: 'read' | 'open' | 'busy' } | null;
  /** 只写一句话 */
  note: string | null;
  /** 认过几张、还有几张没认：另给一颗「识别其余 N 张」 */
  rest: string | null;
  /** 点「识别」时认哪几张 */
  files: string[];
}

export function picturesLook(pictures: readonly ItemPicture[]): PicturesLook {
  const reading = pictures.filter((one) => one.state === 'reading'), done = pictures.filter((one) => one.state === 'done');
  const todo = pictures.filter((one) => one.state === null || one.state === 'failed'), files = todo.map((one) => one.file), many = pictures.length > 1;
  const shown = pictures.filter(hasWords), total = shown.reduce((sum, one) => sum + count(one.text), 0);
  const size = `${total.toLocaleString('en-US')} 字`;
  const opened = shown.length ? { label: many ? `${shown.length} 张，${size}` : size, act: 'open' as const } : null;
  if (reading.length) {
    const all = reading.length + done.length;
    return { cap: { label: all > 1 ? `正在识别 ${done.length + 1}/${all}` : '正在识别', act: 'busy' }, note: null, rest: null, files };
  }
  if (!todo.length) return { cap: opened, note: opened ? null : '图片中没有文字', rest: null, files };
  const failed = todo.filter((one) => one.state === 'failed'), why = failed[0]?.problem;
  const note = why ? `${many ? `${failed.length} 张` : ''}未能识别：${why}` : null, again = failed.length === todo.length ? '重新识别' : '识别';
  if (!done.length) return { cap: { label: many ? `${again} ${todo.length} 张图片` : again, act: 'read' }, note, rest: null, files };
  return { cap: opened, note, rest: `${again}其余 ${todo.length} 张`, files };
}

/** 几张图的字合成一份拷走：不止一张时写明是图几 */
export const copiedWords = (pictures: readonly ItemPicture[]) => {
  const shown = pictures.filter(hasWords);
  return shown.map((one) => `${shown.length > 1 ? `图 ${one.n}\n` : ''}${one.text.trim()}`).join('\n\n');
};
