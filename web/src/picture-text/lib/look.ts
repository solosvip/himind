// 「图片文字」那一行写什么（纯函数）。
import type { PictureWords } from '../../bridge';

/** 一张能认字的图 */
export interface PictureText {
  /** 图片/ 里的文件名 */
  file: string;
  src: string | null;
  /** 从上往下第几张，和 内容.md 里写的一样 */
  number: number;
  words?: PictureWords;
}

const count = (text: string) => [...text.replace(/\s/g, '')].length;
export const hasWords = ({ words }: PictureText) => words?.state === 'done' && words.text.trim() !== '';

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

export function picturesLook(pictures: readonly PictureText[]): PicturesLook {
  const reading = pictures.filter((one) => one.words?.state === 'reading'), done = pictures.filter((one) => one.words?.state === 'done');
  const todo = pictures.filter((one) => !one.words || one.words.state === 'failed'), files = todo.map((one) => one.file), many = pictures.length > 1;
  const shown = pictures.filter(hasWords), total = shown.reduce((sum, one) => sum + count(one.words!.text), 0);
  const size = `${total.toLocaleString('en-US')} 字`;
  const opened = shown.length ? { label: many ? `${shown.length} 张，${size}` : size, act: 'open' as const } : null;
  if (reading.length) {
    const all = reading.length + done.length;
    return { cap: { label: all > 1 ? `正在识别 ${done.length + 1}/${all}` : '正在识别', act: 'busy' }, note: null, rest: null, files };
  }
  if (!todo.length) return { cap: opened, note: opened ? null : '图片中没有文字', rest: null, files };
  const again = todo.every((one) => one.words) ? '重新识别' : '识别';
  if (!done.length) return { cap: { label: many ? `${again} ${todo.length} 张图片` : again, act: 'read' }, note: null, rest: null, files };
  return { cap: opened, note: null, rest: `${again}其余 ${todo.length} 张`, files };
}

/** 几张图的字合成一份拷走：不止一张时写明是图几 */
export const copiedWords = (pictures: readonly PictureText[]) => {
  const shown = pictures.filter(hasWords);
  return shown.map((one) => `${shown.length > 1 ? `图 ${one.number}\n` : ''}${one.words!.text.trim()}`).join('\n\n');
};
