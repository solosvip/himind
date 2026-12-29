// 字旁边的那一片小叶子（图例、最近更新、小卡、拆解进度里长进的主题）：扇形叶带一小段叶柄，整片画在框里。
// 颜色、大小照放它的地方给的样式（fill、width、height）。
import type { CSSProperties } from 'react';
import { leafPath } from './leafShape';

/** 叶柄：从扇形的尖往右下收成一小弯，和叶子一个颜色一起填。照叶面那个方向绕（反着绕，叠着的那一点会被挖空，露出一个白点） */
const STEM = 'M.7 -1Q.9 1.6 2.6 3.4L1.6 4.4Q-.5 2.2 -.7 -1Z';
const MARK = `${leafPath(11)}${STEM}`;

export function LeafMark({ className, style }: { className: string; style?: CSSProperties }) {
  return (
    <svg className={className} viewBox="-12 -16 24 24" aria-hidden style={style}>
      <path d={MARK} />
    </svg>
  );
}
