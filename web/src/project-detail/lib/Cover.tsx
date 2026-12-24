// 点开的那一栏最上面的封面（GitHub这条线第 04 张）：没有的画星图，和墙上是同一张。
// 指着它、或者键盘走到时，右下角浮出两颗按钮（第 09 张）：「更换封面」点开是能换的几张（CoverPicker）；
// 「重做封面」照这个项目重新画一张，要花钱，写着大约多少。正在重做、没画成的一直写在封面上，不用指着。
import { useEffect, useRef, useState } from 'react';
import type { Item, ProjectCoverChoice, ProjectCoversApi, Redraw, Result } from '../../bridge';
import type { ShownCategory } from '../../categories';
import { Icon } from '../../icons';
import { StatusDot, createStore } from '../../parts';
import { ProjectCover, type ProjectFacts } from '../../projects';
import { priceTail } from '../../shared';
import { coverTrouble, openCoverPicker } from './CoverPicker';
import './cover.css';
import { RedrawProgress, RedrawTrouble } from './RedrawState';

export interface CoverProps {
  item: Item;
  project: ProjectFacts;
  category: ShownCategory | undefined;
  /** 能换的几张；还没问到、后台没给的是空的，不出「更换封面」 */
  covers: readonly ProjectCoverChoice[];
  api?: ProjectCoversApi;
  /** 重做到哪了；还没问到、读不懂的是 null，不出「重做封面」 */
  redraw: Redraw | null;
  redraws?: RedrawActs;
}

/** 都回后台说的现在到哪了；没办成的是 null，提示条已经说了 */
export interface RedrawActs {
  /** 画一张，花一张的钱 */
  draw(): Promise<Redraw | null>;
  /** 没画成的那句收起来 */
  dismiss(): Promise<Redraw | null>;
}

export function Cover({ item, project, category, covers, api, redraw, redraws }: CoverProps) {
  /** 自己选的那张正在放进来 */
  const [adding, setAdding] = useState(false);
  /** 换完后台马上回的几张：点开的这一份要再问一次才跟上（covers 换成新的），这中间再打开面板照它 */
  const [replied, setReplied] = useState<{ to: readonly ProjectCoverChoice[]; covers: readonly ProjectCoverChoice[] } | null>(null);
  const known = replied?.to === covers ? replied.covers : covers;
  /** 最近问到的几张；开着的面板也盯着它，重做的画好了跟着多一张 */
  const [latest] = useState(() => createStore(covers));
  useEffect(() => latest.set(covers), [latest, covers]);
  const keep = (result: Result<ProjectCoverChoice[]>) => {
    if (result.ok) setReplied({ to: latest.get(), covers: result.value });
    return result;
  };

  const add = async () => {
    const picked = await api!.pick();
    if (!picked.ok) return coverTrouble(picked);
    if (picked.value === null) return;
    setAdding(true);
    const result = keep(await api!.add(item.id, picked.value));
    setAdding(false);
    if (!result.ok) coverTrouble(result);
  };
  const open = (anchor: HTMLElement) =>
    openCoverPicker(anchor, {
      ...{ project, category, latest },
      covers: known,
      onUse: async (name) => keep(await api!.use(item.id, name)),
      onAdd: () => void add(),
    });

  /** 点了、后台还没回话；连点两下时画面还没跟上，照 sent 认 */
  const [asking, setAsking] = useState(false);
  const sent = useRef(false);
  /** 后台刚回的到哪了：点开的这一份再问一次才跟上（redraw 换成新的），这中间照它 */
  const [told, setTold] = useState<{ to: Redraw | null; redraw: Redraw } | null>(null);
  const state = told?.to === redraw ? told.redraw : redraw;
  const latestRedraw = useRef(redraw);
  useEffect(() => void (latestRedraw.current = redraw), [redraw]);
  const ask = async (what: keyof RedrawActs) => {
    if (sent.current) return;
    sent.current = true;
    setAsking(true);
    const now = await redraws![what]();
    sent.current = false;
    setAsking(false);
    if (now) setTold({ to: latestRedraw.current, redraw: now });
  };

  return (
    <>
      <ProjectCover project={project} category={category} />
      {api && covers.length > 0 && (
        <div className="cover-foot">
          <div className="cover-row">
            <button
              type="button"
              className="cover-act"
              data-act="change"
              aria-disabled={adding || undefined}
              data-busy={adding || undefined}
              onClick={(event) => !adding && open(event.currentTarget)}
            >
              {adding ? <StatusDot state="running" /> : <Icon name="image" size="sm" />}
              {adding ? '正在更换' : '更换封面'}
            </button>
            {/* 点了以后原地变成「正在重做封面」：右下角是封面上最空的一角，左下角常写着项目名 */}
            {redraws && (state?.phase === 'idle' || state?.phase === 'unset') && (
              <button
                type="button"
                className="cover-act"
                data-act="redraw"
                aria-disabled={asking || undefined}
                data-busy={asking || undefined}
                onClick={() => void ask('draw')}
              >
                {asking ? <StatusDot state="running" /> : <Icon name="paintbrush" size="sm" />}
                {`重做封面${priceTail(state.price)}`}
              </button>
            )}
            {state && <RedrawProgress redraw={state} />}
          </div>
          {redraws && state?.phase === 'failed' && (
            <RedrawTrouble redraw={state} busy={asking} onRetry={() => void ask('draw')} onClose={() => void ask('dismiss')} />
          )}
        </div>
      )}
    </>
  );
}
