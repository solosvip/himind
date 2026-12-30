// 文字那一类（提示词第 18 张）：原文直接铺在页上，一排几条（TextCell），怎么排在 textRows；点一条在它那一排下面展开全文（UnfoldText）。
// 底子和图片、视频那几面墙是同一份（KindWall）：来了新的、改分类、撤销、去看原收藏再回来都照它。文字没有合集，也不分「最近」。
import { useCallback } from 'react';
import { useNow } from '../../parts';
import { inFace, type PromptView } from '../../prompts';
import type { Entry } from './entries';
import { KindWall, type KindWallProps } from './KindWall';
import { ENOUGH, peekHeights, peekOf } from './peek';
import { px } from './sizes';
import { ComingNote, TextCell } from './TextCell';
import { columnsOf, noteRows, sameDay, type NoteSpace } from './textRows';
import { UnfoldText } from './UnfoldText';

const HOUR = 3_600_000;
export const noteSpace = (): NoteSpace => ({ gap: px('--prompt-note-gap'), top: px('--prompt-note-top') });
/** 一直照先露出来的那一份算（平时是中文）：换着看原文时，这一条不换位置 */
const FIRST: PromptView['faces'] = new Map();

/** 一列多宽 */
function laneOf(width: number): number {
  const columns = columnsOf(width);
  return Math.floor((width - px('--prompt-note-gap') * (columns - 1)) / columns);
}
/** 几段原文在这么宽的页上各露多高 */
export const noteHeights = (texts: readonly string[], width: number): number[] => peekHeights(texts, laneOf(width));

/** 一格里露着的字；正在来的那一格只有一行题目 */
function wordsOf({ prompt }: Entry, terms: readonly string[], lane: number): string {
  if (!prompt) return '';
  const first = inFace(prompt, { faces: FIRST, q: terms.join(' ') }), { said, from } = peekOf(first, terms, lane);
  const words = first.text.slice(from, from + ENOUGH);
  return said ? `${said}\n${words}` : words;
}

export function TextWall(props: KindWallProps) {
  const { width, shelves, terms } = props, now = useNow(HOUR), sorted = shelves.some((one) => one.key !== null);
  const arrange = useCallback((some: readonly Entry[]) => {
    const lane = laneOf(width), highs = peekHeights(some.map((one) => wordsOf(one, terms, lane)), lane);
    const notes = some.map(({ prompt, coming }, n) => ({ high: highs[n]!, coming: coming !== null, today: prompt !== null && sameDay(prompt.saved, now) }));
    return noteRows(notes, width, noteSpace(), sorted);
  }, [width, now, sorted, terms]);
  return (
    <KindWall {...props} notes label="文字提示词" gap={px('--prompt-note-row')} arrange={arrange} flight={{ round: [0, 0], lead: 0 }}
      renderCell={(cell) => <TextCell {...cell} />} renderBundle={() => null} renderComing={(one) => <ComingNote one={one} />}
      renderPanel={(panel) => <UnfoldText {...panel} />} />
  );
}
