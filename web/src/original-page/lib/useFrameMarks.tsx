// 原版里要标黄的那几处（公众号、普通网页的原版共用）：告诉框里那一段标哪几句（frameMarks.ts），照它说的那一块放一个看不见的记号。
// 标黄、滚到眼前归详情（search 的 useDetailHits）管，框里它看不进去：认这个记号（data-mark-spot），和窗口里找到的一起算。
// 框里还没回话时放的是 data-mark-late：详情先等着，不急着滚到下面文字稿里的那一处；一直不回话的不等了。
// 回话对得上号才作数：换一个词搜的那一下详情会乱排一两帧，框里会照上一个词、照那一瞬的宽再说一回，照它滚就滚到不相干的地方（2026-12-24）。
import { useEffect, useMemo, useRef, useState, type CSSProperties, type RefObject } from 'react';
import { pageMarks, type PageMarked } from './pageMessages';

export interface FrameMarking {
  /** 从搜索结果点开时搜的词，或者知识库点过来的一句原话；没有要标的不给 */
  marks?: readonly string[];
  /** marks 是一句原话：只标它自己那一处 */
  quoted?: boolean;
}

/** 框里最多等前面的图 2.5 秒，再宽一点还没回话就不等了 */
const GIVE_UP_MS = 4000;

/** 问到第几回了：每换一回要标的加一，几个框合着数 */
let asked = 0;

export function useFrameMarks(frame: RefObject<HTMLIFrameElement | null>, { marks, quoted = false }: FrameMarking) {
  const ask = useMemo(() => ++asked, [marks, quoted]);
  const [answer, setAnswer] = useState<PageMarked | null>(null);
  const [width, setWidth] = useState(0);
  const [gaveUp, setGaveUp] = useState(0);
  const latest = useRef({ ask, words: marks ?? [], quoted });
  latest.current = { ask, words: marks ?? [], quoted };
  /** 框里那一段在听了（它一说原版多高）、要标的变了，都说一回；说的总是最新的那一回 */
  const tell = () => {
    const at = frame.current, now = latest.current;
    if (at) at.contentWindow?.postMessage(pageMarks(now.ask, now.words, now.quoted, getComputedStyle(at).getPropertyValue('--c-mark').trim()), '*');
  };
  useEffect(() => {
    tell();
    const timer = setTimeout(() => setGaveUp(ask), GIVE_UP_MS);
    return () => clearTimeout(timer);
  }, [ask]);
  useEffect(() => {
    const at = frame.current!;
    const watch = new ResizeObserver(() => setWidth(at.clientWidth));
    watch.observe(at);
    return () => watch.disconnect();
  }, [frame]);
  /** 框整个缩小着的时候（老网站），位置照缩小的比例算。两种记号各用各的 key：换的时候是换掉一个元素，不是改几个属性——详情只看元素多了少了 */
  const spot = (scale = 1) => {
    if (!marks?.length) return null;
    if (answer?.ask !== ask || Math.abs(answer.width - width) > 1) return gaveUp === ask ? null : <i key="late" hidden data-mark-late="" />;
    if (!answer.box) return null;
    const { left, top, width: wide, height } = answer.box;
    const place = { '--hit-l': left, '--hit-t': top, '--hit-w': wide, '--hit-h': height };
    const vars = Object.fromEntries(Object.entries(place).map(([name, value]) => [name, `${value * scale}px`]));
    return <i key="hit" className="original-hit" aria-hidden="true" data-mark-spot="" style={vars as CSSProperties} />;
  };
  return { tell, hear: setAnswer, spot };
}
