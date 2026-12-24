// 改段落、句子时要算的几样：原文里的出处记号（[^s…]）在编辑框里换成看得懂的〔1〕〔2〕，存的时候换回去；新加的段落排到指定那段后面。
import type { Topic } from '../../bridge';
import { marker } from './marker';

const NUMBER = /〔(\d+)〕/g;

export interface Draft {
  /** 编辑框里的字 */
  text: string;
  /** 〔n〕对应第 n 个记号指的说法 */
  refs: readonly string[];
}

export function toDraft(stored: string): Draft {
  const refs: string[] = [];
  const text = stored.replace(marker(), (_, id: string) => {
    if (!refs.includes(id)) refs.push(id);
    return `〔${refs.indexOf(id) + 1}〕`;
  });
  return { text, refs };
}

/** 换回原文的写法；编号对不上的〔n〕当普通字留着 */
export function fromDraft(text: string, refs: readonly string[]): string {
  return text.replace(NUMBER, (whole, n: string) => {
    const id = refs[Number(n) - 1];
    return id ? `[^${id}]` : whole;
  });
}

/** 新加的那段排到 current 后面时，全部段落该是什么先后 */
export function placedAfter(paragraphs: Topic['paragraphs'], current: string, added: string): string[] {
  const ids = paragraphs.map((one) => one.id).filter((id) => id !== added);
  ids.splice(ids.indexOf(current) + 1, 0, added);
  return ids;
}
