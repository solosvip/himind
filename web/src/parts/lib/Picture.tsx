// 一张图（DESIGN.md「九、动效与反馈」：图片第一次加载出来时淡入；同一张图再次出现不再淡入）。
// 还没给地址、在下、下不成都露浅灰底；外圈一条极细的边盖在图上面（白图不会化进白块里）。
// 地址带着版本（后台换了图就换地址），所以「同一个地址」就是「同一张图」：这次打开窗口以来出现过的记着，
// 长列表滚出去又滚回来、换页回来，直接画出来不再淡入。
// 给了 lostLabel（媒体下载第 01 张：原网站已经拿不到、或者不下载的图从原网站拿不来）：没有地址、加载不出来时画白底灰字的替换图，不露浅灰底。
// keep（GitHub这条线第 09 张，换项目的封面）：同一处换了一张图时，旧的那张先留在底下，新的到了再盖着它淡进来，不先露一下灰底。
// hit（搜索第 07 张）：按意思搜命中的就是这张，外圈那条细边换成一圈强调色的框（sh-hit）。
// action（备份整理第 10 张）：替换图上字下面再放一行（「从备份恢复」），盖在整格那颗看大图的透明按钮上面。
import { useEffect, useState, type HTMLAttributes, type ReactNode } from 'react';
import { tokenMs } from './cssToken';
import { cx } from './cx';
import './picture.css';

const shown = new Set<string>();

type Phase = 'empty' | 'loading' | 'fading' | 'shown' | 'failed';

interface Drawn {
  src: string | null;
  phase: Phase;
  /** 垫在底下的旧的那张 */
  under: string | null;
}

export interface PictureProps extends Omit<HTMLAttributes<HTMLSpanElement>, 'children'> {
  /** 图的地址；null 是还没有（在下、还没做好） */
  src: string | null;
  /** 读屏念的；列表里的配图旁边有正文，写空 */
  alt?: string;
  /** 下不成时（头像拿它换成单字头像） */
  onFail?(): void;
  /** 外圈那条细边：几张拼在一起时（推文的图片网格）由外面整块画一圈，每张自己不画 */
  edge?: boolean;
  /** 拿不到时替换图上的字（unavailableLabel：「原图已不可访问」）；不给就照旧露浅灰底 */
  lostLabel?: string;
  /** 按意思搜命中的就是这张：框起来 */
  hit?: boolean;
  /** 替换图上字下面那一行（只在画替换图时画） */
  action?: ReactNode;
  /** 换图时旧的先留着，新的盖着它淡进来。同一处只画同一样东西的才写（换成另一条收藏的，不该露出上一条的图） */
  keep?: boolean;
}

export function Picture({ src, alt = '', onFail, edge = true, lostLabel, hit = false, action, keep = false, className, ...rest }: PictureProps) {
  const [state, setState] = useState<Drawn>(() => ({ src, phase: first(src), under: null }));
  // 地址换了（缩略图下好了、换了头像）：照新地址重来
  const { phase, under } = state.src === src ? state : swapped(state, src, keep);
  if (state.src !== src) setState({ src, phase, under });
  // 盖满了：底下的旧图拿掉
  const covered = under !== null && phase === 'fading';
  useEffect(() => {
    if (!covered) return;
    const timer = setTimeout(() => setState((now) => ({ ...now, phase: 'shown', under: null })), tokenMs('--t-swap'));
    return () => clearTimeout(timer);
  }, [covered, src]);
  const gone = lostLabel !== undefined && (phase === 'empty' || phase === 'failed');
  return (
    <span {...rest} className={cx('picture', className)} data-phase={gone ? 'lost' : phase} data-edge={edge ? undefined : 'none'} data-hit={hit || undefined}>
      {gone &&
        (action ? (
          <span className="picture-lost" data-action="">
            <span role="img" aria-label={lostLabel}>
              {lostLabel}
            </span>
            {action}
          </span>
        ) : (
          <span className="picture-lost" role="img" aria-label={lostLabel}>
            {lostLabel}
          </span>
        ))}
      {under && <img key={under} className="picture-under" src={under} alt="" draggable={false} />}
      {src && phase !== 'failed' && (
        <img
          key={keep ? src : 'only'}
          src={src}
          alt={alt}
          decoding="async"
          draggable={false}
          onLoad={() => {
            if (shown.has(src) && !under) return setState({ src, phase: 'shown', under: null });
            shown.add(src);
            setState({ src, phase: 'fading', under });
          }}
          onError={() => {
            setState({ src, phase: 'failed', under: null });
            onFail?.();
          }}
        />
      )}
    </span>
  );
}

const first = (src: string | null): Phase => (src === null ? 'empty' : shown.has(src) ? 'shown' : 'loading');

function swapped(was: Drawn, src: string | null, keep: boolean): Drawn {
  if (!keep || !src) return { src, phase: first(src), under: null };
  // 新的还没盖满又换回来：底下那张就是它，早就画好了
  if (was.under === src) return { src, phase: 'shown', under: null };
  const under = was.phase === 'shown' || was.phase === 'fading' ? was.src : was.under;
  return { src, phase: under ? 'loading' : first(src), under };
}
