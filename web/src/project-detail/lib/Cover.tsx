// 点开的那一栏最上面的封面（GitHub这条线第 04 张）：没有的画星图，和墙上是同一张。
// 指着它、或者键盘走到时，右下角浮出「更换封面」（第 09 张），点开是能换的几张（CoverPicker）。
import { useEffect, useRef, useState } from 'react';
import type { Item, ProjectCoverChoice, ProjectCoversApi, Result } from '../../bridge';
import type { ShownCategory } from '../../categories';
import { Icon } from '../../icons';
import { StatusDot } from '../../parts';
import { ProjectCover, type ProjectFacts } from '../../projects';
import { coverTrouble, openCoverPicker } from './CoverPicker';
import './cover.css';

export interface CoverProps {
  item: Item;
  project: ProjectFacts;
  category: ShownCategory | undefined;
  /** 能换的几张；还没问到、后台没给的是空的，不出「更换封面」 */
  covers: readonly ProjectCoverChoice[];
  api?: ProjectCoversApi;
}

export function Cover({ item, project, category, covers, api }: CoverProps) {
  /** 自己选的那张正在放进来 */
  const [adding, setAdding] = useState(false);
  /** 换完后台马上回的几张：点开的这一份要再问一次才跟上（covers 换成新的），这中间再打开面板照它 */
  const [replied, setReplied] = useState<{ to: readonly ProjectCoverChoice[]; covers: readonly ProjectCoverChoice[] } | null>(null);
  const known = replied?.to === covers ? replied.covers : covers;
  const latest = useRef(covers);
  useEffect(() => void (latest.current = covers), [covers]);
  const keep = (result: Result<ProjectCoverChoice[]>) => {
    if (result.ok) setReplied({ to: latest.current, covers: result.value });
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
    openCoverPicker(anchor, { project, category, covers: known, onUse: async (name) => keep(await api!.use(item.id, name)), onAdd: () => void add() });

  return (
    <>
      <ProjectCover project={project} category={category} />
      {api && covers.length > 0 && (
        <button
          type="button"
          className="cover-act"
          aria-disabled={adding || undefined}
          data-busy={adding || undefined}
          onClick={(event) => !adding && open(event.currentTarget)}
        >
          {adding ? <StatusDot state="running" /> : <Icon name="image" size="sm" />}
          {adding ? '正在更换' : '更换封面'}
        </button>
      )}
    </>
  );
}
