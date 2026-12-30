// 各节先收着的一页（开头写了结论的、行太多的），下面哪几节展开着：点进别的页再回来还是刚才那样；要去里面的一句时先把那一节打开。
import { useMemo, useState } from 'react';
import { saidIn, type Section, type TopicPlan } from '../plan';
import type { Head } from '../outline';
import { tuckedIn } from '../Wrong';
import type { Folds } from './Folded';

/** 开头收着的那几句有误的，在展开着的名单里写这个 */
const WRONG = 'wrong';

/** 有误的几句太多时收着：展开了没有 */
export interface Wrongs {
  open: boolean;
  still: boolean;
  onToggle(): void;
}

/** 每个主题展开着哪几节 */
const kept = new Map<string, ReadonlySet<string>>();

interface Options {
  /** 一步步看时各节全摊开 */
  off: boolean;
  /** 从哪一句走进来的：它那一节一打开就展开着 */
  first: string | null;
}

/** 排在开头、不收的两节 */
const onTop = ({ use }: Section) => use === 'verdict' || use === 'myths';

/** 这一句写在下面哪一节里、收着的那几句有误的里：展开了才看得到；写在开头那几条里的、不在页上的是 null */
function homeOf(plan: TopicPlan, claim: string): string | null {
  if (tuckedIn(plan.wrong).some((one) => one.id === claim)) return WRONG;
  const section = plan.sections.find((one) => !onTop(one) && one.parts.some((part) => saidIn(part).includes(claim)));
  if (section) return section.facet;
  if (plan.unused.some((one) => one.id === claim)) return 'unused';
  return plan.loose.some((one) => one.id === claim) ? 'loose' : null;
}

export function useFolds(topic: string, plan: TopicPlan, heads: readonly Head[], { off, first }: Options) {
  const [{ opened, still }, set] = useState<Pick<Folds, 'opened' | 'still'>>(() => {
    const was = kept.get(topic) ?? new Set<string>(), home = first && homeOf(plan, first);
    return { opened: home ? new Set([...was, home]) : was, still: true };
  });
  const open = (next: ReadonlySet<string>, still = false) => {
    kept.set(topic, next);
    set({ opened: next, still });
  };
  const toggle = (id: string) => open(opened.has(id) ? new Set([...opened].filter((one) => one !== id)) : new Set([...opened, id]));
  const wrongs: Wrongs = { open: opened.has(WRONG), still, onToggle: () => toggle(WRONG) };
  const on = plan.folded && !off;
  const folds = useMemo(() => {
    if (!on) return null;
    // 常见误解、待补充排在上面，不收
    const myths = plan.sections.find((one) => one.use === 'myths')?.facet, rows = heads.map((one) => one.key).filter((key) => key !== 'gaps' && key !== myths);
    const all = rows.every((key) => opened.has(key));
    return {
      opened,
      still,
      all,
      onToggle: toggle,
      onAll: () => open(new Set([...(all ? [] : rows), ...(opened.has(WRONG) ? [WRONG] : [])])),
    };
  }, [on, plan, heads, opened, still]);
  /** 展开一节，马上要滑过去看它 */
  const unfold = (id: string) => void (opened.has(id) || open(new Set([...opened, id]), true));
  /** 展开这一句在的那一节；点的就是开头那几条里的（spot），已经在眼前，下面的不动 */
  const reveal = (claim: string, spot: string | null = null) => {
    if (spot && plan.sections.some((one) => onTop(one) && one.parts.some((part) => spot.startsWith(`${part.id}.`)))) return;
    const home = homeOf(plan, claim);
    if (home) unfold(home);
  };
  return { folds, wrongs, reveal, unfold };
}
