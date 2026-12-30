// 一节里一行一件事：左边小名字，右边短句，后面跟着条件、谁说的、哪天。换过的有「改过」，点开看原来那句；说不准的、有了新说法的，下面一行写为什么。
// 按存入顺序一步步看时只写谁说的：条件、改过都是走完才看得出来的。
import { useState, type ReactNode } from 'react';
import type { Claim } from '../../../bridge';
import { Icon } from '../../../icons';
import { withDates } from '../prose';
import { By, SayLine, type Picking } from '../Say';
import { Spelled } from '../Spelled';
import { Grow } from '../fold/Grow';
import { oldsOf, type Ages } from './ages';
import { OldSay } from './OldSay';
import { whenText, type Row } from './rows';
import './rows.css';

type Drawn = Picking & { at: string };

/** 一行后面跟着的几样 */
function Notes({ claim, at, by, ages }: Pick<Drawn, 'at' | 'by'> & { claim: Claim; ages: Ages }) {
  const [open, setOpen] = useState(false);
  const { now, onOpenOriginal, onGo } = ages, when = whenText(claim, ages.happened.has(claim.id), now);
  const olds = oldsOf(claim, ages), from = claim.supports[0]?.item;
  return (
    <>
      {when && <> <small className="tp-cond"><Spelled text={when} /></small></>}
      <By at={at} by={by} />
      {claim.whole && from && (
        <> <button type="button" className="tp-row-act part-focus" onClick={() => onOpenOriginal(from, claim.id)}>看原文</button></>
      )}
      {claim.editedFields.includes('text') && <> <small className="tp-by">已编辑</small></>}
      {olds.length > 0 && (
        <>
          {' '}
          <button type="button" className="tp-row-act part-focus" aria-expanded={open} onClick={() => setOpen(!open)}>
            改过<Icon name="chevronD" size="sm" />
          </button>
        </>
      )}
      {claim.doubt !== null && (
        <small className="tp-doubt">
          <b>说不准</b>
          <Spelled text={withDates(claim.doubt, now)} />
        </small>
      )}
      {claim.newer && (
        <small className="tp-doubt">
          <b>有新说法</b>
          <Spelled text={withDates(claim.newer.why, now)} />
          {claim.newer.claim && (
            <> <button type="button" className="tp-row-act part-focus" onClick={() => onGo(claim.newer!.claim!)}>查看</button></>
          )}
        </small>
      )}
      {olds.length > 0 && (
        <Grow as="div" className="tp-olds" show={open}>
          {olds.map((old) => <OldSay key={old.id} old={old} short {...ages} />)}
        </Grow>
      )}
    </>
  );
}

/** under 是依据：窗口窄到一栏时摆在点中的那一行下面，不摆在整节末尾 */
export function RowList({ rows, at, under, ...picking }: Drawn & { rows: readonly Row[]; under: ReactNode }) {
  const { byId, by, ages, picked } = picking;
  return (
    <ul className="tp-pairs tp-rows">
      {rows.map(({ claim, name, line }, i) => {
        const spot = `${at}.${i}`, own = byId.get(claim), more = name !== '' && name === rows[i - 1]?.name;
        return (
          // 挨着几行讲的是同一样东西，名字只写一次；还没有名字的，话从最左边写起
          <li key={claim} data-more={more || undefined} data-bare={!name || undefined}>
            {name && <b>{!more && name}</b>}
            <span>
              <SayLine line={line} at={spot} {...picking} />
              {own && ages ? <Notes claim={own} at={spot} by={by} ages={ages} /> : <By at={spot} by={by} />}
            </span>
            {under && picked === claim && <div className="tp-under">{under}</div>}
          </li>
        );
      })}
    </ul>
  );
}
