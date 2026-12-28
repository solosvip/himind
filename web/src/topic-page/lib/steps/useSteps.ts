// 按存入顺序看：停在第几步，放没放着。走出去再退回来，还停在那一步；重新点进来的，先看整页。
import { useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import type { Topic } from '../../../bridge';
import { useNav, type Page } from '../../../nav';
import { useEditing } from '../editing';
import { stepAt, stepsOf, type Step, type StepView } from './steps';

/** 放的时候一步停多久（毫秒） */
const HOLD = 5200;
/** 前进后退里的那一页停在第几步 */
const stayed = new WeakMap<Page, number>();

let back: (() => boolean) | null = null;
/** Esc：放着的先停下，再回整页；都没有回 false，外壳接着退一页 */
export const stepBack = (): boolean => back?.() ?? false;

export interface Stepping {
  /** 一共哪几步；不到两条收藏、没写成正文的是空的 */
  steps: readonly Step[];
  /** 停在第几步，从 1 数；看着整页是 null */
  at: number | null;
  view: StepView | null;
  playing: boolean;
  /** 这一页正改着字：换不了步 */
  busy: boolean;
  go(at: number | null): void;
  /** 放、停。看着整页、停在最后一步时，从第一步放起 */
  toggle(): void;
}

interface Options {
  /** 从哪一句走进来的：先看整页 */
  whole: boolean;
  /** 换一步以前叫一声；rewind 是从头放，先回到顶上 */
  onMove(rewind: boolean): void;
}

export function useSteps(topic: Topic, { whole, onMove }: Options): Stepping {
  const { page } = useNav();
  const [here] = useState(page);
  const steps = useMemo(() => stepsOf(topic), [topic]);
  const [asked, setAsked] = useState<number | null>(() => (whole ? null : (stayed.get(here) ?? null)));
  const [playing, setPlaying] = useState(false);
  const last = steps.length, at = asked === null || !last ? null : Math.min(asked, last);
  const view = useMemo(() => (at === null ? null : stepAt(topic, steps, at)), [topic, steps, at]);
  const editing = useEditing();
  const busy = useMemo(() => [topic, ...topic.paragraphs, ...topic.claims].some((one) => one.id === editing?.id), [topic, editing]);

  const move = (to: number | null, rewind = false) => {
    if (to === at) return;
    onMove(rewind);
    if (to === null) stayed.delete(here);
    else stayed.set(here, to);
    setAsked(to);
  };
  const latest = useRef(move);
  useLayoutEffect(() => {
    latest.current = move;
  });

  useEffect(() => {
    if (!playing || at === null) return;
    const timer = setTimeout(() => {
      latest.current(at + 1);
      if (at + 1 >= last) setPlaying(false);
    }, HOLD);
    return () => clearTimeout(timer);
  }, [playing, at, last]);

  // 放着的时候在别处按下就停：人要自己看了
  useEffect(() => {
    if (!playing) return;
    const press = (event: PointerEvent) => {
      if (!(event.target as Element).closest('[data-play]')) setPlaying(false);
    };
    window.addEventListener('pointerdown', press, true);
    return () => window.removeEventListener('pointerdown', press, true);
  }, [playing]);

  useEffect(() => {
    const own = () => {
      if (playing) setPlaying(false);
      else if (at !== null) latest.current(null);
      else return false;
      return true;
    };
    back = own;
    return () => {
      if (back === own) back = null;
    };
  }, [playing, at]);

  // 从工具栏点了「改名」：改的是整页
  useLayoutEffect(() => {
    if (!busy) return;
    setPlaying(false);
    latest.current(null);
  }, [busy]);

  const go = (to: number | null) => {
    setPlaying(false);
    move(to);
  };
  const toggle = () => {
    if (playing) return setPlaying(false);
    const over = at === null || at >= last;
    setPlaying(true);
    move(over ? 1 : at + 1, over);
  };
  return { steps, at, view, playing, busy, go, toggle };
}
