// 知识库每一页底下那个框：打一句话，回车或点圆按钮在整个知识库里找，去找到的那一页。在哪一页找都到那里，退得回来；再搜一句也记一步。
import { useLayoutEffect, useRef, useState, type FormEvent, type KeyboardEvent } from 'react';
import { Icon } from '../../icons';
import { kbPage, navGo } from '../../nav';
import { isComposing } from '../../parts';
import type { Size, Stone } from './grow';

/** 后台只看前五百个字 */
const LONGEST = 500;

const field = () => document.querySelector<HTMLInputElement>('.kt-ask input');

/** 刚搜的那一句：找到的那一页还没接住它；空着是只要把光标放进下一页的框里 */
let sent: string | null = null;
/** 是刚搜过来的，不是退回来的（画的时候问） */
export const justAsked = (q: string) => sent === q;

/** 把光标放进框里（右上角那颗放大镜）；里面有字就全选上，接着打就是换一句。这一页还空着、没有框的，去整棵树那儿的框 */
export function focusAsk() {
  const box = field();
  if (!box) {
    sent = '';
    return navGo(kbPage());
  }
  box.focus();
  box.select();
}

/** 不长在树底下的框：离底边这么高 */
const LOW = { half: 170, height: 44, fromBottom: 66 };
export const lowStone = ({ height }: Size): Stone => ({ half: LOW.half, height: LOW.height, top: height - LOW.fromBottom });

export interface AskBoxProps {
  cx: number;
  stone: Stone;
  hint?: string;
  /** 正看着哪一句找到的：框里留着它 */
  q?: string;
  /** 字没改又按了回车：再找一回 */
  onAgain?(): void;
}

export function AskBox({ cx, stone, hint = '在知识库中搜索', q = '', onAgain }: AskBoxProps) {
  const [text, setText] = useState(q);
  const input = useRef<HTMLInputElement>(null);
  // 刚搜过来的：换了一页，焦点接着在框里，光标在字后面
  useLayoutEffect(() => {
    if (!justAsked(q)) return;
    sent = null;
    input.current!.focus();
    input.current!.setSelectionRange(q.length, q.length);
  }, [q]);

  const submit = (event: FormEvent) => {
    event.preventDefault();
    const asked = text.trim();
    if (!asked) return;
    if (asked === q) return onAgain?.();
    sent = asked;
    navGo(kbPage(['find', asked]));
  };
  // Esc 先离开框，再按一下才是退一页；拼音打到一半的 Esc 归输入法
  const leave = (event: KeyboardEvent<HTMLInputElement>) => {
    if (event.key !== 'Escape' || isComposing(event.nativeEvent)) return;
    event.preventDefault();
    event.currentTarget.blur();
  };

  return (
    <form className="kt-ask" style={{ left: cx - stone.half, top: stone.top, width: stone.half * 2, height: stone.height }} onSubmit={submit}>
      <Icon name="search" size="md" />
      <input
        ref={input}
        type="text"
        aria-label={hint}
        placeholder={hint}
        autoComplete="off"
        spellCheck={false}
        maxLength={LONGEST}
        value={text}
        onChange={(event) => setText(event.target.value)}
        onKeyDown={leave}
      />
      {/* 在框里按回车是同一件事：Tab 不停在它上面，直接到结果 */}
      <button type="submit" className="part-focus" aria-label="搜索" tabIndex={-1} disabled={!text.trim()}>
        <Icon name="up" size="sm" />
      </button>
    </form>
  );
}
