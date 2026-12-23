// 菜单里直接挑的一行：左边名字，右边一颗小胶囊装着几样，现在选的那样垫着亮块（播放速度、清晰度）。点了就换，菜单不关，看得到换成了什么。
// 几样一样宽，亮块滑过去；键盘停在这一行时 ←→ 换（Menu.tsx）。读屏念成一组单选。
import { useState, type CSSProperties, type PointerEvent } from 'react';
import type { MenuChoicesEntry } from './menuModel';

export function MenuChoices({ id, index, entry, highlighted, onPointerMove }: {
  id: string;
  index: number;
  entry: MenuChoicesEntry;
  highlighted: boolean;
  onPointerMove: (event: PointerEvent<HTMLElement>) => void;
}) {
  const [picked, setPicked] = useState(() => entry.options.findIndex((one) => one.checked));
  return (
    <div id={id} data-index={index} className="menu-choices" role="group" aria-label={entry.label} data-highlighted={highlighted || undefined} onPointerMove={onPointerMove}>
      <span className="menu-name">{entry.label}</span>
      <span className="menu-choices-set" style={{ '--count': entry.options.length, '--at': Math.max(0, picked) } as CSSProperties}>
        {picked >= 0 && <span className="menu-choices-lens" />}
        {entry.options.map((one, i) => (
          <button
            key={one.label}
            type="button"
            tabIndex={-1}
            role="menuitemradio"
            aria-checked={i === picked}
            className="menu-choice"
            onClick={(event) => {
              event.stopPropagation();
              if (i === picked) return;
              setPicked(i);
              one.onSelect();
            }}
          >
            {one.label}
          </button>
        ))}
      </span>
    </div>
  );
}
