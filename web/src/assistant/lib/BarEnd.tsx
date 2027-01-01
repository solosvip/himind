// 框最右边：收着写按什么键到这里；有说过的话是「展开」；刚答完的那句改过东西，前面是「撤销」；在答的时候是「停止」；
// 开着写回车会做什么，和那颗交出去的按钮；带着写好的标注时，收着也有那颗按钮。摆着一屏等他点的，是一颗写着字的按钮（send）。
import { Icon } from '../../icons';
import { Button, Keycap, RowButton } from '../../parts';

export interface BarEndProps {
  /** 光标在框里，或者展开着 */
  big: boolean;
  busy: boolean;
  /** 能展开说过的话：有说过的，框里什么都没放 */
  more: boolean;
  /** 回车会做什么；这一下做不了的 able 是 false */
  does: string;
  able: boolean;
  /** 带着写好的标注 */
  noted: boolean;
  /** 回车是交给助手 */
  asks: boolean;
  /** 回车是把点好的一屏交出去：那颗按钮写什么 */
  send: string | null;
  shortcut: string | undefined;
  /** 刚答完的那句改的撤得了 */
  onUndo: (() => void) | null;
  onMore(): void;
  onStop(): void;
}

/** 按它的时候光标留在框里 */
const stay = (event: React.MouseEvent) => event.preventDefault();

export function BarEnd({ big, busy, more, does, able, asks, send, noted, shortcut, onUndo, onMore, onStop }: BarEndProps) {
  return (
    <>
      {big && <span className="askbar-does">{does}</span>}
      {!big && !busy && !more && !noted && shortcut && <Keycap>{shortcut}</Keycap>}
      {onUndo && <Button className="askbar-undo" variant="secondary" size="sm" onMouseDown={stay} onClick={onUndo}>撤销</Button>}
      {more && <RowButton className="askbar-more" icon="up" label="展开说过的话" onMouseDown={stay} onClick={onMore} />}
      {busy && (
        <button type="button" className="askbar-stop part-focus" aria-label="停止" data-tip="停止" onMouseDown={stay} onClick={onStop}><i /></button>
      )}
      {big && send && !busy && (
        <Button className="askbar-send" variant="primary" size="sm" type="submit" tabIndex={-1} onMouseDown={stay}>{send}</Button>
      )}
      {!send && (big || noted) && (able || !(busy || more)) && (
        <button className="askbar-go part-focus" aria-label={asks ? '发送' : '搜索'} tabIndex={-1} disabled={!able} onMouseDown={stay}>
          <Icon name="arrowRight" size="sm" />
        </button>
      )}
    </>
  );
}
