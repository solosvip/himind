// 主题页底下那一条：这一页是一条收藏一条收藏长出来的，在这里从第一条看到查证，或者放一遍。
// 找东西收成右边一颗放大镜，点了原地换成框，离开再换回来。
import { useLayoutEffect, useRef, useState, type KeyboardEvent } from 'react';
import { Icon } from '../../../icons';
import { focusAsk } from '../../../knowledge-tree';
import { dateText } from '../../../shared';
import { nameOf } from '../From';
import { PageAsk } from '../PageAsk';
import type { Step } from './steps';
import type { Stepping } from './useSteps';
import './steps.css';

/** 多于这么多条，不一颗一颗排 */
const MOST = 9;
/** 从最全的试起，放得下哪种摆哪种。name 写着这一条的名字；row 一步一颗排开，没有的收成「‹ 6 / 20 ›」 */
const LOOKS = ['name row', 'row', 'name', ''];
/** 离窗口两边至少留一点 */
const EDGE = 12;
const NAME = '按存入顺序看', FIND = '在知识库中搜索';

interface DockProps {
  stepping: Stepping;
  now: Date;
  size: { width: number; height: number };
  /** 对着正文的中线摆 */
  middle: number;
}

export function Dock({ stepping, now, size, middle }: DockProps) {
  const { steps, at, playing, busy, go, toggle } = stepping;
  const box = useRef<HTMLDivElement>(null), find = useRef<HTMLButtonElement>(null);
  const [asking, setAsking] = useState(false);
  /** 打了一半的字：离开了再点开还在 */
  const [draft, setDraft] = useState('');
  /** 按 Esc 离开框的：焦点回到放大镜上 */
  const back = useRef(false);
  const items = steps.filter((one) => one !== null).length, last = steps.length;

  useLayoutEffect(() => {
    if (asking) focusAsk();
    else if (back.current) find.current!.focus();
    back.current = false;
  }, [asking]);

  // 字有多宽估不准，挨个量
  useLayoutEffect(() => {
    const dock = box.current;
    if (!dock) return;
    for (const look of LOOKS.filter((one) => items <= MOST || !one.includes('row'))) {
      dock.dataset.look = look;
      if (dock.offsetWidth <= size.width - EDGE * 2) break;
    }
    const half = dock.offsetWidth / 2, center = Math.max(EDGE + half, Math.min(middle, size.width - EDGE - half));
    dock.style.left = `${Math.round(center - half)}px`;
  });

  if (asking) {
    const leave = (text: string, by: 'escape' | 'away') => {
      back.current = by === 'escape';
      setDraft(text);
      setAsking(false);
    };
    return <PageAsk size={size} at={middle} draft={draft} onLeave={leave} />;
  }

  const says = (step: Step, i: number) =>
    step ? `第 ${i + 1} 条：${nameOf(step)}，${dateText(new Date(step.savedAt), now)}存入` : '查证';
  /** 整页排在最后一步后面；两头接起来 */
  const turn = (by: number) => {
    const to = ((at ?? last + 1) - 1 + by + last + 1) % (last + 1);
    go(to === last ? null : to + 1);
    return to;
  };
  const key = (event: KeyboardEvent<HTMLElement>) => {
    const by = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[event.key];
    if (!by) return;
    event.preventDefault();
    event.currentTarget.querySelectorAll('button')[turn(by)]!.focus();
  };
  const radio = (to: number | null) => {
    const on = at === to;
    return { type: 'button', role: 'radio', 'aria-checked': on, tabIndex: on ? 0 : -1, disabled: busy, onClick: () => go(to) } as const;
  };
  return (
    <div className="tp-dock" ref={box}>
      <div className="tp-dock-bar">
        <button
          type="button"
          className="tp-dock-play part-focus"
          data-play={playing ? 'on' : 'off'}
          data-tip={playing ? '暂停' : '播放'}
          aria-label={playing ? '暂停' : '播放'}
          disabled={busy}
          onClick={toggle}
        >
          <Icon name={playing ? 'pause' : 'play'} size="md" />
        </button>
        <span className="tp-dock-name">{NAME}</span>
        <div className="tp-dock-row" role="radiogroup" aria-label={NAME} onKeyDown={key}>
          {steps.map((step, i) => {
            const name = says(step, i), own = step ? { 'data-num': '', 'data-tip': name } : {};
            return (
              <button key={step?.key ?? ''} {...radio(i + 1)} {...own} className="part-focus" aria-label={name}>
                {step ? i + 1 : '查证'}
              </button>
            );
          })}
          <button {...radio(null)} className="part-focus">
            整页
          </button>
        </div>
        <div className="tp-dock-turn" role="group" aria-label={NAME}>
          <button type="button" className="part-focus" data-num="" data-tip="上一步" aria-label="上一步" disabled={busy} onClick={() => turn(-1)}>
            <Icon name="back" size="sm" />
          </button>
          <span aria-live="polite">{at === null ? `共 ${items} 条` : at > items ? '查证' : `${at} / ${items}`}</span>
          <button type="button" className="part-focus" data-num="" data-tip="下一步" aria-label="下一步" disabled={busy} onClick={() => turn(1)}>
            <Icon name="forward" size="sm" />
          </button>
          <button type="button" className="part-focus" aria-pressed={at === null} disabled={busy} onClick={() => go(null)}>
            整页
          </button>
        </div>
      </div>
      <button type="button" className="tp-dock-find part-focus" ref={find} data-tip={FIND} aria-label={FIND} onClick={() => setAsking(true)}>
        <Icon name="search" size="md" />
      </button>
    </div>
  );
}
