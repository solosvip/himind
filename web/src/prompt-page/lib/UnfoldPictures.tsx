// 展开的那块左边：大图，底下一行小图（一条里有几张的）。先垫墙上那张小的，原样取来、解好码再盖上去：不先解码，大图会卡一下。
// 比例不一样的几张，换看时钉住左上角长成新的大小，字那一栏不动。点大图收起。两张都加载不出来的，写一句原图没了。
import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { animate, Picture, tokenMs, tokenText, unavailableLabel } from '../../parts';
import type { Shot } from './pictureRows';
import type { UnfoldSizes } from './unfoldSizes';

export interface UnfoldPicturesProps {
  shots: readonly Shot[];
  sizes: UnfoldSizes;
  /** 正看着第几张 */
  face: number;
  onFace(face: number): void;
  onClose(): void;
}

export function UnfoldPictures({ shots, sizes, face, onFace, onClose }: UnfoldPicturesProps) {
  const big = useRef<HTMLButtonElement>(null), was = useRef({ face, width: 0, height: 0 });
  const { width, height } = sizes.shots[face]!;
  useLayoutEffect(() => {
    const from = was.current;
    was.current = { face, width, height };
    if (from.face === face || (from.width === width && from.height === height)) return;
    const frames = [from, { width, height }].map((one) => ({ width: `${one.width}px`, height: `${one.height}px` }));
    animate(big.current!, frames, { duration: tokenMs('--t-layout'), easing: tokenText('--ease-layout') });
  }, [face, width, height]);
  return (
    <div className="prompt-pics" style={{ width: sizes.lane }}>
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

function Whole({ shot: { small, full } }: { shot: Shot }) {
  const [ready, setReady] = useState<string | null>(null), [bad, setBad] = useState<readonly string[]>([]);
  useEffect(() => {
    if (!full || full === small) return;
    let live = true;
    const image = new Image();
    image.src = full;
    image.decode().then(() => live && setReady(full), () => live && setBad((was) => [...was, full]));
    return () => void (live = false);
  }, [full, small]);
  const under = small !== null && !bad.includes(small), over = ready !== null && ready === full;
  if (!under && !over && (!full || bad.includes(full))) return <Picture src={null} edge={false} lostLabel={unavailableLabel('image')} />;
  return (
    <>
      {under && <img key={small} src={small} alt="" draggable={false} onError={() => setBad((was) => [...was, small])} />}
      {over && <img key={full} className="prompt-whole" src={full} alt="" decoding="sync" draggable={false} />}
    </>
  );
}
