// 几条收藏的线收拢到一片叶子上：还没定是空叶子（虚边），办了长成绿的；不归类的叶子收起来、线变淡。
// 叶子在左边那几条来源和右边的字中间；横着多宽跟着版面走，竖着的位置照固定的行高算。
import { useSize } from '../../knowledge-tree';
import { tokenPx } from '../../parts';
import { leafPath } from '../../strands';
import { bend, converge } from './waiting';

/** 线头那个小圈的半径 */
const SEED = 3;

export function Converge({ count, state }: { count: number; state: 'open' | 'done' | 'gone' }) {
  const [ref, size] = useSize();
  const pitch = { row: tokenPx('--kb-wt-row'), gap: tokenPx('--sp-16'), head: tokenPx('--sp-20') };
  const { from, leaf } = converge(count, pitch);
  const start = tokenPx('--sp-16');
  const end = size ? size.width - tokenPx('--kb-wt-tip') : 0;
  const height = count * (pitch.row + pitch.gap);
  return (
    <div className="kb-wt-mid" ref={ref} data-state={state} aria-hidden="true">
      {size && size.width > 0 && (
        <svg width={size.width} height={height}>
          {/* 小圈是空心的、透出纸：线从圈边上起，不从圈里穿过去 */}
          {from.map((y) => (
            <path key={y} className="kb-wt-line" d={bend(start + SEED, y, end, leaf)} />
          ))}
          {state !== 'gone' && (
            <g transform={`translate(${end} ${leaf}) rotate(90)`}>
              <path className="kb-wt-leaf" d={leafPath(tokenPx('--kb-wt-leaf') + count)} />
            </g>
          )}
          {from.map((y) => (
            <circle key={y} className="kb-wt-seed" cx={start} cy={y} r={SEED} />
          ))}
        </svg>
      )}
    </div>
  );
}
