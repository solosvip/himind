// 页上能收放的一块（一行、一组、整节）怎么来、怎么走：页面摆好以后才有的，从没有长到这么高；不要了的先收到没有，再从页上拿掉。
import { createContext, useContext, useEffect, useLayoutEffect, useRef, useState, type HTMLAttributes, type RefObject } from 'react';
import { reducedMotion } from '../../../parts';
import { fold, unfold } from './folding';

interface Above {
  /** 上一层早就在页上了；跟它一起来的直接摆着，不另外长 */
  settled: RefObject<boolean>;
  /** 上一层正整块收着，里面的不用自己再收 */
  leaving: boolean;
}
const AboveContext = createContext<Above>({ settled: { current: false }, leaving: false });

interface GrowProps extends HTMLAttributes<HTMLElement> {
  as: 'section' | 'div' | 'li';
  show?: boolean;
  /** 这一回直接摆好，不慢慢长：马上要量它里面的东西在哪 */
  still?: boolean;
}

export function Grow({ as: Tag, show = true, still = false, ...rest }: GrowProps) {
  const above = useContext(AboveContext);
  const at = useRef<HTMLElement | null>(null);
  /** 画过一回了；这一块早就在页上了 */
  const born = useRef(false), settled = useRef(false);
  /** 收完了，不在页上 */
  const [gone, setGone] = useState(!show);
  if (show && gone) setGone(false);
  const folding = useRef<Animation[]>([]);
  const folds = !show && !above.leaving;

  useLayoutEffect(() => {
    if (!gone && !still && (born.current || above.settled.current)) unfold(at.current!);
  }, [gone]);
  useLayoutEffect(() => {
    // 减少动态效果时直接换：不然补上来的已经在了，走的还占着地方，底下的要跳两回
    if (folds && reducedMotion()) return setGone(true);
    const was = folding.current, now = folds && !gone ? fold(at.current!) : [];
    folding.current = now;
    if (now.length) void Promise.all(now.map((one) => one.finished)).then(() => folding.current === now && setGone(true), () => undefined);
    // 收到一半又要它了：从这儿长回去
    else if (!gone) for (const one of was) one.reverse();
  }, [gone, folds]);
  useEffect(() => {
    born.current = true;
    settled.current = !gone;
  }, [gone]);

  if (gone) return null;
  return (
    <AboveContext value={{ settled, leaving: !show || above.leaving }}>
      <Tag ref={(el: HTMLElement | null) => void (at.current = el)} {...rest} />
    </AboveContext>
  );
}
