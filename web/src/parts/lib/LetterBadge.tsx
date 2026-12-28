// 首字方块（DESIGN.md「零件」）：没有图标的东西（一个工具）拿名字的头一个字当图标，浅绿底、墨绿的宋体字。
// 平时 kb-face-w 见方；用它的地方要大一点的，在自己的样式里改它的宽、高、圆角和字号。
import './letterBadge.css';

/** 第一个汉字或字母（大写），开头的符号、引号跳过 */
export const firstLetter = (name: string): string => (name.match(/[\p{L}\p{N}]/u)?.[0] ?? '·').toUpperCase();

export function LetterBadge({ name }: { name: string }) {
  return (
    <span className="letter-badge" aria-hidden="true">
      {firstLetter(name)}
    </span>
  );
}
