// 作者目录右边的字母条（新原型 作者目录.js 的 dir-index）：A～Z 和 #，有作者的字母是强调色、没有的淡灰；
// 点一下、按住上下拖，跳到那一组（没有这个字母就跳到它后面最近的一组），按着的那个字母放大。只在按名字排时有。
// 键盘找人用上面的筛选框，字母不进 Tab 的顺序。
import { useRef, useState, type PointerEvent } from 'react';

const LETTERS = [...'ABCDEFGHIJKLMNOPQRSTUVWXYZ#'];

export function LetterIndex({ present, onJump }: { present: ReadonlySet<string>; onJump(letter: string): void }) {
  const [hot, setHot] = useState<string | null>(null);
  const nav = useRef<HTMLElement>(null);
  const jump = (event: PointerEvent<HTMLElement>) => {
    const box = nav.current?.getBoundingClientRect();
    if (!box) return;
    const at = document.elementFromPoint(box.left + box.width / 2, event.clientY);
    const letter = at instanceof HTMLElement ? at.closest<HTMLElement>('[data-letter]')?.dataset.letter : undefined;
    if (!letter || letter === hot) return;
    setHot(letter);
    onJump(letter);
  };
  const stop = () => setHot(null);
  return (
    <nav
      ref={nav}
      className="dir-index"
      aria-label="按字母跳转"
      data-drag={hot === null ? undefined : ''}
      onPointerDown={(event) => {
        event.preventDefault();
        event.currentTarget.setPointerCapture(event.pointerId);
        jump(event);
      }}
      onPointerMove={(event) => {
        if (hot !== null) jump(event);
      }}
      onPointerUp={stop}
      onPointerCancel={stop}
    >
      {LETTERS.map((letter) => (
        <span key={letter} className="dir-idx" data-letter={letter} data-off={present.has(letter) ? undefined : ''} data-hot={hot === letter ? '' : undefined}>
          {letter}
        </span>
      ))}
    </nav>
  );
}
