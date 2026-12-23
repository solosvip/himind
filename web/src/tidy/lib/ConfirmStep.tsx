// 第 2、3 步共用一个布局（开始以后原地变成进度，位置一点不动，照用户点过头的小样）：上面按先后三件事（恢复到本机 → 备份 → 从备份删除），
// 一件一行，没开始时左边写第几件，开始以后换成状态标记；下面列出这一回要处理的每一条，能按怎么处理分开看。
// 从备份删除那一行的右边选 7 天后删（默认，期间能撤销）还是立即删；开始以后不能再改。三行写什么、每一条成没成在 runTexts.ts。
import { useId, useMemo, useState } from 'react';
import { TIDY_REGRET_DAYS } from '../../bridge';
import { Icon } from '../../icons';
import { LongList } from '../../long-list';
import { Segmented, StatusMark } from '../../parts';
import { dateText } from '../../shared';
import { DiffText, useRowHeight } from './DiffText';
import { changed, type Choice, type Difference, type Edits, type Plan } from './model';
import { markOf, type DropWhen, type Progress } from './progress';
import { resultOf, runRows, type Place } from './runTexts';
import { CHOICE_ICON, CHOICE_NAME, SHOWN_NAME, type PlaceNames } from './texts';

/** 列表里的先后：要删的在最前（最该看清楚），取消的在最后 */
const ORDER: readonly (Choice | null)[] = ['delete', 'restore', 'keep', null];
/** 按怎么处理分开看的一样：取消的是这一回改回没决定的 */
type Shown = Choice | 'cancel';
const shownOf = (choice: Choice | null): Shown => choice ?? 'cancel';

/** 7 天后是哪天：照日历加，不照毫秒加（夏令时那天也对） */
function dueDay(now: Date): string {
  const due = new Date(now);
  due.setDate(due.getDate() + TIDY_REGRET_DAYS);
  return dateText(due, now);
}

interface Props {
  differences: readonly Difference[];
  edits: Edits;
  plan: Plan;
  places: readonly Place[];
  when: DropWhen;
  onWhen(next: DropWhen): void;
  /** 开始了以后做到哪了；没开始是确认那一步 */
  progress: Progress | null;
  /** 做完以后重新列出来的（还在的是没做成的）；还没做完是 null */
  after: ReadonlyMap<string, Difference> | null;
  now: Date;
  names: PlaceNames;
}

export function ConfirmStep({ differences, edits, plan, places, when, onWhen, progress, after, now, names }: Props) {
  const day = dueDay(now);
  return (
    <div className="sheet-stage tidy-stage">
      <div className="tidy-run-list">
        {runRows({ plan, when, progress, places, day }).map((row, index) => {
          const mark = row.step && markOf(row.step);
          return (
            <div key={row.id} className="tidy-run-row" data-row={row.name} data-none={row.none || undefined}>
              {mark ? <StatusMark state={mark} value={row.step!.value} label={`${row.name}的进度`} /> : <span className="tidy-run-no">{index + 1}</span>}
              <div className="tidy-run-text">
                <div className="tidy-run-name">
                  {row.name}
                  {row.sum && <span className="tidy-run-sum">{row.sum}</span>}
                </div>
                <div className="tidy-run-desc" data-tone={row.tone}>
                  {row.text}
                </div>
              </div>
              {row.id === 'erase' && plan.delete.count > 0 && !progress && (
                <Segmented
                  surface="block"
                  label="何时从备份删除"
                  value={when}
                  onChange={onWhen}
                  options={[
                    { value: 'later', label: `${TIDY_REGRET_DAYS} 天后删除` },
                    { value: 'now', label: '立即删除' },
                  ]}
                />
              )}
            </div>
          );
        })}
      </div>
      {plan.deleteLost > 0 && <p className="tidy-warn">{`要删除的内容中有 ${plan.deleteLost} 条的原网站已不存在，删除后将永久丢失。`}</p>}
      <Decided differences={differences} edits={edits} progress={progress} after={after} when={when} day={day} now={now} names={names} />
    </div>
  );
}

/** 这一回要处理的每一条，能按怎么处理分开看；做完以后写每一条成没成。几千条也只画看得见的几十行（长列表） */
function Decided({
  differences,
  edits,
  progress,
  after,
  when,
  day,
  now,
  names,
}: {
  differences: readonly Difference[];
  edits: Edits;
  progress: Progress | null;
  after: ReadonlyMap<string, Difference> | null;
  when: DropWhen;
  day: string;
  now: Date;
  names: PlaceNames;
}) {
  const all = useMemo(() => {
    const mine = differences.filter((one) => changed(one, edits));
    return ORDER.flatMap((choice) => mine.filter((one) => edits.get(one.key) === choice).map((one) => ({ one, choice })));
  }, [differences, edits]);
  const used = ORDER.filter((choice) => all.some((each) => each.choice === choice));
  const [showing, setShowing] = useState<Shown | 'all'>('all');
  const shown = showing === 'all' ? all : all.filter((each) => shownOf(each.choice) === showing);
  const place = `整理备份确认/${useId()}/${showing}`;
  const rowHeight = useRowHeight();
  return (
    <>
      <div className="tidy-tools">
        <Segmented<Shown | 'all'>
          surface="block"
          label="看哪些内容"
          value={showing}
          onChange={setShowing}
          options={[
            { value: 'all' as const, label: '全部', count: all.length },
            ...used.map((choice) => ({
              value: shownOf(choice),
              label: SHOWN_NAME[shownOf(choice)],
              count: all.filter((each) => each.choice === choice).length,
            })),
          ]}
        />
      </div>
      <div className="tidy-list" tabIndex={0}>
        <LongList
          key={place}
          rows={shown}
          rowKey={({ one }) => one.key}
          estimate={() => rowHeight}
          place={place}
          fromStart
          label="要处理的内容"
          renderRow={({ one, choice }) => {
            const result = resultOf(one, choice, { progress, after, when, day });
            const before = one.choice ? CHOICE_NAME[one.kind][one.choice] : '';
            return (
              <li className="tidy-row">
                <div className="tidy-row-main">
                  <DiffText one={one} now={now} names={names} problem={result?.problem ?? null} />
                </div>
                <span className="tidy-plan" data-choice={shownOf(choice)} data-done={result?.mark}>
                  <Icon name={result?.icon ?? (choice ? CHOICE_ICON[choice] : 'undo')} size="sm" />
                  {result?.text ?? (choice ? CHOICE_NAME[one.kind][choice] : `取消「${before}」`)}
                </span>
              </li>
            );
          }}
        />
      </div>
    </>
  );
}
