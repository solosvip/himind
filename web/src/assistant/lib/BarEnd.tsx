// 框最右边：收着写按什么键到这里；有说过的话是「展开」；在答的时候是「停下」；开着写回车会做什么，和那颗交出去的按钮。
import { Icon } from '../../icons';
import { Keycap, RowButton } from '../../parts';

export interface BarEndProps {
  /** 光标在框里，或者展开着 */
  big: boolean;
  busy: boolean;
  /** 能展开说过的话：有说过的，框里什么都没放 */
  more: boolean;
  /** 回车会做什么；这一下做不了的 able 是 false */
  does: string;
  able: boolean;
  /** 回车是交给助手 */
  asks: boolean;
  shortcut: string | undefined;
  onMore(): void;
  onStop(): void;
}

/** 按它的时候光标留在框里 */
const stay = (event: React.MouseEvent) => event.preventDefault();

export function BarEnd({ big, busy, more, does, able, asks, shortcut, onMore, onStop }: BarEndProps) {
  return (
    <>
      {big && <span className="askbar-does">{does}</span>}
      {!big && !busy && !more && shortcut && <Keycap>{shortcut}</Keycap>}
      {more && <RowButton className="askbar-more" icon="up" label="展开说过的话" onMouseDown={stay} onClick={onMore} />}
      {busy && (
        <button type="button" className="askbar-stop part-focus" aria-label="停下" data-tip="停下" onMouseDown={stay} onClick={onStop}><i /></button>
      )}
      {big && (able || !(busy || more)) && (
        <button className="askbar-go part-focus" aria-label={asks ? '发送' : '搜索'} tabIndex={-1} disabled={!able} onMouseDown={stay}>
          <Icon name="arrowRight" size="sm" />
        </button>
      )}
    </>
  );
}
