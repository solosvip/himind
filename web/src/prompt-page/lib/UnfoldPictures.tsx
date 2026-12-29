// 展开的那块左边：大图，底下一行小图（一条里有几张的）。先垫墙上那张小的，原样取来、解好码再盖上去：不先解码，大图会卡一下。
// 比例不一样的几张，换看时钉住左上角长成新的大小，字那一栏不动；换上了别的图（提示词第 13 张）也一样，新的淡进来盖住原来那张。
// 点大图收起。两张都加载不出来的，写一句原图没了。
import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { animate, Picture, tokenMs, tokenText, unavailableLabel } from '../../parts';
import type { Shot } from './pictureRows';
import type { UnfoldSizes } from './unfoldSizes';

export interface UnfoldPicturesProps {
  shots: readonly Shot[];
  sizes: UnfoldSizes;
  /** 正看着第几张 */
  face: number;
  /** 早就展开着了：头一回画这一栏时，是刚补上的图，没有哪张可以接，淡进来 */
  opened: boolean;
  onFace(face: number): void;
  onClose(): void;
}

export function UnfoldPictures({ shots, sizes, face, opened, onFace, onClose }: UnfoldPicturesProps) {
  const big = useRef<HTMLButtonElement>(null), { width, height } = sizes.shots[face]!, src = shots[face]!.full;
  const was = useRef({ face, src, width: 0, height: 0 }), [late] = useState(opened);
  useLayoutEffect(() => {
    const from = was.current, el = big.current!;
    was.current = { face, src, width, height };
    if ((from.face === face && from.src === src) || (from.width === width && from.height === height)) return;
    const frames = [from, { width, height }].map((one) => ({ width: `${one.width}px`, height: `${one.height}px` }));
    // 换上别的图，墙多半也跟着重排：让它别再把画面拉伸着放大一回
    el.dataset.grows = '';
    animate(el, frames, { duration: tokenMs('--t-layout'), easing: tokenText('--ease-layout') }).finished.then(() => delete el.dataset.grows, () => undefined);
  }, [face, src, width, height]);
  return (
    <div className="prompt-pics" data-late={late || undefined} style={{ width: sizes.lane }}>
      <button ref={big} type="button" className="prompt-big" data-fly="" data-part="face" aria-label="收起" style={{ width, height }} onClick={onClose}>
        <Whole shot={shots[face]!} />
      </button>
      {shots.length > 1 && (
        <div className="prompt-thumbs">
          {shots.map((shot, index) => (
            <button key={index} type="button" className="prompt-thumb part-focus" aria-label={shot.sheet ? '整张拼图' : `第 ${index + 1} 张`}
              aria-current={index === face || undefined} onClick={() => onFace(index)}>
              {shot.small && <img src={shot.small} alt="" draggable={false} onError={(event) => void (event.currentTarget.style.visibility = 'hidden')} />}
            </button>
          ))}
        </div>
      )}
    </div>
  );
}

/** 解好码了回 true。偶尔有解不了、画得出来的：量得到多大就算好 */
function decoded(src: string): Promise<boolean> {
  const image = new Image();
  image.src = src;
  return image.decode().then(() => true, () => image.naturalWidth > 0);
}

function Whole({ shot: { small, full } }: { shot: Shot }) {
  const [ready, setReady] = useState<readonly string[]>([]), [bad, setBad] = useState<readonly string[]>([]), top = useRef<string | null>(null);
  /** 换了一张的：原来那张垫在底下，新的淡进来盖满了再拿掉 */
  const [laid, setLaid] = useState({ small, full, was: null as string | null });
  if (laid.small !== small || laid.full !== full) setLaid({ small, full, was: top.current });
  useEffect(() => {
    let live = true;
    for (const src of new Set([small, full])) if (src) void decoded(src).then((good) => live && (good ? setReady : setBad)((some) => [...some, src]));
    return () => void (live = false);
  }, [small, full]);
  const under = small !== null && !bad.includes(small) && (!laid.was || ready.includes(small)), over = full !== null && full !== small && ready.includes(full);
  useEffect(() => void (top.current = over ? full : under ? small : laid.was));
  if ([small, full].every((src) => src === null || bad.includes(src))) return <Picture src={null} edge={false} lostLabel={unavailableLabel('image')} />;
  const covered = () => setLaid((now) => ({ ...now, was: null }));
  return (
    <>
      {laid.was && <img src={laid.was} alt="" draggable={false} />}
      {under && (
        <img key={small} className={laid.was ? 'prompt-whole' : undefined} src={small} alt="" decoding="sync" draggable={false} onAnimationEnd={covered} />
      )}
      {over && <img key={full} className="prompt-whole" src={full} alt="" decoding="sync" draggable={false} onAnimationEnd={covered} />}
    </>
  );
}
