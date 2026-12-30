// 一步步看时右边写的：这一步是哪条收藏，它带来了几处什么，点一处滑到页上那一句；最后一步写查证查过几处、因此改了哪些。
import { Fragment } from 'react';
import type { Claim, SourceItem } from '../../../bridge';
import { dateText, dayDate } from '../../../shared';
import { ClaimMarkIcon } from '../ClaimMark';
import { From } from '../From';
import { checkedOn } from '../original/heading';
import { heldBy, type TopicPlan } from '../plan';
import type { Site, Sites } from '../sites';
import { Spelled } from '../Spelled';
import { GROUPS, type Step, type StepView } from './steps';
import './steps.css';

interface StepPanelProps {
  step: Step;
  /** 第几步 */
  at: number;
  view: StepView;
  plan: TopicPlan;
  sites: Sites;
  now: Date;
  onOpenOriginal(key: string): void;
  /** 滑到页上那一句 */
  onGo(claim: string): void;
}

/** 一共查了几处，分两种写；以前查的没记是哪种。「原始出处 2 处」不从中间折行 */
function lookedAt({ all }: Sites) {
  const many = (role: Site['role']) => all.filter((one) => one.role === role).length;
  const kinds = ([['origin', '原始出处'], ['third', '第三方'], [null, '其他来源']] as const).filter(([role]) => many(role) > 0);
  return kinds.map(([role, name], i) => (
    <Fragment key={name}>
      {i > 0 && '、'}
      <span className="tp-amount">{`${name} ${many(role)} 处`}</span>
    </Fragment>
  ));
}

function ItemHead({ item, nth, now, onOpen }: { item: SourceItem; nth: number; now: Date; onOpen(): void }) {
  return (
    <>
      <header>
        <b>{`第 ${nth} 条`}</b>
        <span>{`${dateText(new Date(item.savedAt), now)}存入`}</span>
      </header>
      <b className="tp-entry">
        <button type="button" className="tp-go part-focus" onClick={onOpen}>
          {item.title || '查看原文'}
        </button>
      </b>
      <From item={item} now={now} dated={false} />
    </>
  );
}

export function StepPanel({ step, at, view, plan, sites, now, onOpenOriginal, onGo }: StepPanelProps) {
  const day = checkedOn([...plan.byId.values()]);
  const aside = (claim: Claim): string => {
    if (!step) {
      const third = sites.all.filter((one) => one.role === 'third' && sites.of(claim).includes(one.key)).length;
      return third ? `第三方 ${third} 处` : '';
    }
    const kind = view.fresh.get(claim.id);
    return kind === 'new' ? claim.kind : kind === 'again' ? `共 ${heldBy(claim)} 条` : '';
  };
  return (
    <div className="tp-step">
      {step ? (
        <ItemHead item={step} nth={at} now={now} onOpen={() => onOpenOriginal(step.key)} />
      ) : (
        <>
          <header>
            <b>查证</b>
            {day && <span>{dateText(dayDate(day), now)}</span>}
          </header>
          <p className="tp-why">已逐句核对，共查阅{lookedAt(sites)}。</p>
        </>
      )}
      {GROUPS[step ? 'item' : 'check'].map(([kind, name]) => {
        const claims = plan.order.flatMap((id) => (view.fresh.get(id) === kind ? plan.byId.get(id)! : []));
        return (
          claims.length > 0 && (
            <Fragment key={kind}>
              <h4>{`${name} ${claims.length} 处`}</h4>
              <ul className="tp-got">
                {claims.map((claim) => (
                  <li key={claim.id}>
                    <button type="button" className="part-focus" onClick={() => onGo(claim.id)}>
                      <ClaimMarkIcon mark={claim.mark} />
                      <span><Spelled text={claim.text} /></span>
                      <small>{aside(claim)}</small>
                    </button>
                  </li>
                ))}
              </ul>
            </Fragment>
          )
        );
      })}
    </div>
  );
}
