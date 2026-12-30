// 常见误解：左边是流传的那句话，底下画着红波浪线；右边是其实怎样，和正文里的句子一样点得着。
// 收藏里有人这么说过、查下来有误的，左边也点得着：看谁说的、错在哪。
import { Words } from '../../../parts';
import { holding, Leaves, SayLine, type Picking } from '../Say';
import type { Myths } from './read';

export function MythList({ rows, at, ...picking }: Picking & Pick<Myths, 'rows'> & { at: string }) {
  return (
    <ul className="tp-myths">
      {rows.map((row, i) => {
        const spot = `${at}.${i}`, { claims, box, text } = holding(row.wrong, `${spot}.wrong`, picking);
        return (
          <li key={i}>
            <b {...box}>
              <span className="tp-held tp-myth" {...text}>
                <Words text={row.name} />
              </span>
              <Leaves claims={claims} spot={`${spot}.wrong`} {...picking} />
            </b>
            <span>
              <SayLine line={row.line} at={spot} {...picking} />
            </span>
          </li>
        );
      })}
    </ul>
  );
}
