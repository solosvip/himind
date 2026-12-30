// 时间线：事情是怎么走到今天的，最近的在最上面。左边哪天，中间一根细线一天一个点，右边发生了什么、谁说的，下面是那天起不算数了的旧句。
// 点那一句，去正文里它在的那一行。和「按存入顺序看」是两件事：那个看这一页怎么攒出来的。
import type { KeyboardEvent, ReactNode } from 'react';
import type { Moment } from '../../../bridge';
import { withDates } from '../prose';
import { Spelled } from '../Spelled';
import type { Ages } from './ages';
import { OldSay } from './OldSay';
import { onText } from './rows';
import './timeLine.css';

interface TimeLineProps {
  moments: readonly Moment[];
  ages: Ages;
  /** 点着的那一句 */
  picked: string | null;
  /** 页上有没有这一句 */
  has(claim: string): boolean;
}

/** 一整句点得着的字。不用 button：它自成一块，句子折了行，后面的「谁说的」就跟不上最后一个字 */
function Go({ onGo, children }: { onGo(): void; children: ReactNode }) {
  const press = (event: KeyboardEvent) => {
    if (event.key !== 'Enter' && event.key !== ' ') return;
    event.preventDefault();
    onGo();
  };
  return <span role="button" tabIndex={0} className="tp-event part-focus" onClick={onGo} onKeyDown={press}>{children}</span>;
}

export function TimeLine({ moments, ages, picked, has }: TimeLineProps) {
  return (
    <ol className="tp-time">
      {moments.map((one, i) => {
        const claim = one.claims.find(has), words = <Spelled text={withDates(one.text, ages.now)} />;
        return (
          <li key={`${one.on} ${i}`} data-on={(picked !== null && one.claims.includes(picked)) || undefined}>
            <time dateTime={one.on}>
              {onText(one.on, ages.now)}
              {one.published && <small>发布</small>}
            </time>
            <div>
              <p>
                {claim ? (
                  <Go onGo={() => ages.onGo(claim)}>{words}</Go>
                ) : (
                  <span className="tp-event">{words}</span>
                )}
                {one.who.length > 0 && <> <small className="tp-by">{one.who.join('、')}</small></>}
              </p>
              {one.olds.map((id) => ages.past.get(id)).map((old) => old && <OldSay key={old.id} old={old} brief {...ages} />)}
            </div>
          </li>
        );
      })}
    </ol>
  );
}
