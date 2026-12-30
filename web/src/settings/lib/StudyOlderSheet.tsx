// 「读取以前的收藏」：左边挑来源，右边挑分类，一样都不挑就是全部；底下写照这样挑有几条、预计花多少，点「开始读取」才读（知识库第 39 张）。
// 每个来源、分类后面写还有几条没读过，读过的不算，所以停下以后再开，剩下的就是没读完的；上回挑的先替用户勾着。
import { useEffect, useMemo, useState } from 'react';
import type { Category, StudyOlder, StudyPick, StudyState, WindowShell } from '../../bridge';
import { categoryIcon, childIds } from '../../categories';
import { Icon, type IconName } from '../../icons';
import { Button, CheckRow, Sheet } from '../../parts';
import { countText, newest } from '../../shared';
import { sourceById } from '../../sources';
import { ALL, categoryChoices, stillThere, toggled } from './studyPick';
import { expected } from './studyState';
import './study.css';

export function StudyOlderSheet({ open, shell, state, onClose, onStart }: {
  open: boolean;
  shell: WindowShell;
  state: StudyState;
  onClose(): void;
  /** 回开始了没有 */
  onStart(pick: StudyPick): Promise<boolean>;
}) {
  const [older, setOlder] = useState<StudyOlder | null>(null);
  const [categories, setCategories] = useState<readonly Category[]>([]);
  const [pick, setPick] = useState<StudyPick | null>(null);
  const [problem, setProblem] = useState<string | null>(null);
  const [starting, setStarting] = useState(false);
  const [turns] = useState(newest);

  // 打开：分类叫什么、各有几条、上回挑的
  useEffect(() => {
    if (!open) return;
    let live = true;
    setProblem(null);
    void Promise.all([shell.categories.list(), shell.study.older(ALL)]).then(([named, counted]) => {
      if (!live) return;
      if (named.ok) setCategories(named.value);
      if (!counted.ok) return setProblem(counted.reason === 'offline' ? '无法连接后台' : counted.message);
      setOlder(counted.value);
      setPick(stillThere(counted.value.picked, counted.value));
    });
    return () => {
      live = false;
      setPick(null);
    };
  }, [open, shell]);
  // 换了挑法：照新挑的数一遍；数字没回来以前留着原来的
  const [count, setCount] = useState<number | null>(null);
  useEffect(() => {
    if (!pick) return setCount(null);
    const mine = turns.ask();
    void shell.study.older(pick).then((result) => {
      if (!turns.take(mine, result.ok)) return;
      if (result.ok) setCount(result.value.count);
      setProblem(result.ok ? null : result.reason === 'offline' ? '无法连接后台' : result.message);
    });
  }, [pick, shell, turns]);

  const choices = useMemo(() => (older ? categoryChoices(older, categories, pick?.categories ?? []) : []), [older, categories, pick]);
  const start = async () => {
    if (!pick) return;
    setStarting(true);
    const done = await onStart(pick);
    setStarting(false);
    if (done) onClose();
  };
  const cost = count ? expected(state, count) : '';
  const note = problem ?? (count === null ? '' : count ? `共 ${countText(count, ' ')} 条${cost && `，${cost}`}` : '没有尚未读取的收藏');
  return (
    <Sheet
      open={open && (older !== null || problem !== null)}
      onClose={onClose}
      title="读取以前的收藏"
      foot={
        <>
          <span className="sheet-note" data-tone={problem ? 'error' : undefined} aria-live="polite">{note}</span>
          <Button onClick={onClose}>取消</Button>
          <Button variant="primary" busy={starting} disabled={!pick || !count} onClick={() => void start()}>开始读取</Button>
        </>
      }
    >
      <div className="study-pick">
        <div role="group" aria-label="来源">
          <Line icon="list" name="全部来源" checked={!pick?.sources.length} onChange={() => setPick((now) => now && { ...now, sources: [] })} />
          {older?.sources.map(({ id, count }) => (
            <Line key={id} icon={sourceById(id)?.icon ?? 'book'} name={sourceById(id)?.name ?? id} count={count} checked={pick?.sources.includes(id) ?? false}
              onChange={(next) => setPick((now) => now && { ...now, sources: toggled(now.sources, id, next) })} />
          ))}
        </div>
        <div role="group" aria-label="分类">
          <Line icon="list" name="全部分类" checked={!pick?.categories.length} onChange={() => setPick((now) => now && { ...now, categories: [] })} />
          {choices.map(({ category, count, under, within }) => (
            <Line key={category.id} icon={categoryIcon(category)} name={category.name} count={count} under={under} disabled={within}
              checked={within || (pick?.categories.includes(category.id) ?? false)}
              onChange={(next) => setPick((now) =>
                now && { ...now, categories: toggled(now.categories, category.id, next, childIds(category.id, categories)) })} />
          ))}
        </div>
      </div>
    </Sheet>
  );
}

function Line({ icon, name, count, under, checked, disabled, onChange }: {
  icon: IconName;
  name: string;
  count?: number;
  under?: boolean;
  checked: boolean;
  disabled?: boolean;
  onChange(next: boolean): void;
}) {
  return (
    <CheckRow className="study-line" checked={checked} disabled={disabled} data-under={under || undefined} data-pick={name} onChange={onChange}>
      <Icon name={icon} size="sm" />
      <span className="study-line-name">{name}</span>
      {count !== undefined && <span className="study-line-count">{countText(count)}</span>}
    </CheckRow>
  );
}
