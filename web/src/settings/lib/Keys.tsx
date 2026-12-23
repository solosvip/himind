// 快捷键里的键：一颗键一个键帽（DESIGN.md「八、零件」键帽）。
import { Fragment } from 'react';

/** 墨迹不在字框正中的几个符号，画的时候挪回正中（量过：⌃ 最高，↩ 偏高，方括号偏低） */
const GLYPH: Record<string, string> = { '⌃': 'top', '↩': 'high', '[': 'low', ']': 'low' };

/** 一组键：['⌥', '⌘', 'S'] 画成三颗 */
export function Keys({ keys }: { keys: readonly string[] }) {
  return (
    <span className="keys">
      {keys.map((key, n) => (
        <kbd key={n} className="key" data-wide={key.length > 1 ? '' : undefined}>
          <Glyph of={key} />
        </kbd>
      ))}
    </span>
  );
}

/** 一颗键上的字，不带键帽 */
export const Glyph = ({ of }: { of: string }) => <span data-glyph={GLYPH[of]}>{of}</span>;

/** 改不了的那些怎么按：字和键混着排（「⌘ 点按」「Esc 或 空格」）；字写字符串，一组键写数组 */
export function How({ parts }: { parts: readonly (string | readonly string[])[] }) {
  return (
    <span className="how">
      {parts.map((part, n) => (
        <Fragment key={n}>{typeof part === 'string' ? <span className="how-word">{part}</span> : <Keys keys={part} />}</Fragment>
      ))}
    </span>
  );
}
