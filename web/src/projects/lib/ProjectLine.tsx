// 一个项目的那句话，最多两行（怎么折见 words.ts）。width 是这一栏多宽：两行放得下的折成差不多长；放不下的、没给宽的照常排满，后面省略。
import { Fragment } from 'react';
import { Marked, tokenText } from '../../parts';
import { textWidth } from '../../tweet';
import { partsOf } from './words';

/** 那句话的字号（projects.css 用的字体令牌写成「400 15px/22px …」） */
const charOf = () => parseFloat(tokenText('--type-body-tight').split(' ')[1] ?? '');

/** 那句话排几行（最多两行）；char 是字号 */
export const lineCount = (line: string, width: number, char: number) => (line ? Math.min(2, Math.ceil((textWidth(line) * char) / width)) : 0);

export function ProjectLine({ line, width, marks }: { line: string; width?: number; marks?: readonly string[] }) {
  if (!line) return null;
  const even = width !== undefined && (textWidth(line) * charOf()) / width <= 2;
  return (
    <div className="project-line" data-even={even || undefined}>
      {marks?.length ? (
        <Marked text={line} words={marks} />
      ) : (
        partsOf(line).map((words, i) => (
          <span key={i} className="project-line-part">
            {words.map((word, n) => (
              <Fragment key={n}>
                {word}
                <wbr />
              </Fragment>
            ))}
          </span>
        ))
      )}
    </div>
  );
}
