// 数字那一行（推文详情的日期和查看、转帖、喜欢、回复，Reddit 帖子的赞、赞同、评论，YouTube 视频的观看、赞，几处一个样子）：
// 发布那天在最前（几点几分放在悬停说明里），每个数加粗正文色、后面跟一个灰字；拿不到的那一项不写，一项都没有就不画。
// 「·」是单独一个元素，两边一样宽；挤不下时只在「·」处折行。外面那一层的间距各处自己定（className）。
import { Fragment, type ReactNode } from 'react';
import { dateText, fullTimeText } from '../../shared';
import './countsLine.css';

export interface CountsLineProps {
  publishedAt: Date | null;
  /** [写好的数（拿不到是 null），后面那个字] */
  counts: readonly (readonly [string | null, string])[];
  /** 整行的悬停说明：这些数是哪来的 */
  tip: string;
  className: string;
}

export function CountsLine({ publishedAt, counts, tip, className }: CountsLineProps) {
  const parts: { key: string; node: ReactNode }[] = [];
  if (publishedAt) {
    parts.push({
      key: 'time',
      node: (
        <time className="counts-part" dateTime={publishedAt.toISOString()} title={fullTimeText(publishedAt)}>
          {dateText(publishedAt, new Date())}
        </time>
      ),
    });
  }
  for (const [n, word] of counts) {
    if (n === null) continue;
    parts.push({
      key: word,
      node: (
        <span className="counts-part">
          <b>{n}</b>
          {word}
        </span>
      ),
    });
  }
  if (parts.length === 0) return null;
  return (
    <div className={`counts-line ${className}`} title={tip}>
      {parts.map((part, n) => (
        <Fragment key={part.key}>
          {n > 0 && (
            <span className="counts-dot" aria-hidden>
              ·
            </span>
          )}
          {part.node}
        </Fragment>
      ))}
    </div>
  );
}
