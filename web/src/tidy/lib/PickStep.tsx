// 第 1 步：四类差异分开看，一条收藏一行；按来源、按有什么筛；全选、按着 ⇧ 连着选；勾好了在下面那一排定怎么办（照用户点过头的小样）。
// 定好的那一行右边写着怎么办（点 × 取消），勾自动去掉，接着处理下一批。只给看的两类没有勾，也没有下面那一排。
// 后台记着的决定也照样写在右边（以前选了只留在备份的，随时能改主意）；上回没做成的，原因标红写在那行小字后面。
// 键盘：Tab 进列表停在一行上，↑↓ 换行，空格勾，⇧↑↓ 连着勾（和全选一样算成批勾的），⌘A 全选。几千处差异也只画看得见的几十行（长列表）。
import { useId, useMemo, useRef, useState, type KeyboardEvent } from 'react';
import { LongList, type LongListHandle } from '../../long-list';
import { Button, CheckBox, CheckRow, EmptyState, Segmented, Select, Tag } from '../../parts';
import { SOURCES } from '../../sources';
import { DiffText, useRowHeight } from './DiffText';
import {
  allState,
  choiceOf,
  choicesOf,
  countOf,
  decidable,
  decide,
  failedOf,
  KINDS,
  matches,
  partsOf,
  pickRange,
  sumOf,
  toggleAll,
  toggleOne,
  undecide,
  type Choice,
  type Difference,
  type Edits,
  type Kind,
  type Part,
  type Picked,
  type Skipped,
} from './model';
import { barText, CHOICE_ICON, CHOICE_NAME, FAILED_NAME, KIND_EMPTY, KIND_NAME, KIND_NOTE, PART_NAME, problemText, type PlaceNames } from './texts';

const ALL = 'all';
const NO_SKIP: Skipped = { lost: 0, missing: 0 };
/** Tab 停的那一行滚出眼前这么多行以外，换成眼前那一行（滚远了的那行没画，Tab 就进不了列表） */
const NEAR = 12;

export function PickStep({
  differences,
  edits,
  onEdits,
  now,
  names,
}: {
  differences: readonly Difference[];
  edits: Edits;
  onEdits(next: Edits): void;
  now: Date;
  names: PlaceNames;
}) {
  const [kind, setKind] = useState<Kind>(() => KINDS.find((one) => countOf(differences, one)) ?? 'only');
  const [source, setSource] = useState<string>(ALL);
  const [part, setPart] = useState<Part | typeof ALL>(ALL);
  const [picked, setPicked] = useState<Picked>(new Map());
  const [last, setLast] = useState<string | null>(null);
  const [skipped, setSkipped] = useState<Skipped>(NO_SKIP);
  const list = useRef<HTMLDivElement>(null);
  const long = useRef<LongListHandle>(null);
  const [stop, setStop] = useState(0);
  // 换类、换筛选是另一张列表，从头看；这一回里换回来，回到刚才看到的地方
  const place = `整理备份/${useId()}/${kind}/${source}/${part}`;
  const rowHeight = useRowHeight();

  const ofKind = useMemo(() => differences.filter((one) => one.kind === kind), [differences, kind]);
  const shown = useMemo(
    () =>
      ofKind.filter((one) =>
        matches(one, {
          source: source === ALL ? null : source,
          part: part === ALL ? null : part,
        }),
      ),
    [ofKind, source, part],
  );
  const sources = useMemo(() => SOURCES.filter((one) => ofKind.some((each) => each.source === one.id)), [ofKind]);
  const parts = useMemo(() => (['image', 'video', 'file', 'whole'] as const).filter((one) => ofKind.some((each) => partsOf(each).includes(one))), [ofKind]);
  const active = decidable(kind);
  const sum = sumOf(shown, picked);
  const all = allState(shown, picked);

  const show = (next: Kind) => {
    setKind(next);
    setSource(ALL);
    setPart(ALL);
    setPicked(new Map());
    setLast(null);
    setStop(0);
    setSkipped(NO_SKIP);
  };
  const pick = (next: Picked) => {
    setPicked(next);
    setSkipped(NO_SKIP);
  };
  const settle = (choice: Choice) => {
    const here = new Set(shown.map((one) => one.key));
    const result = decide(shown, new Map([...picked].filter(([key]) => here.has(key))), choice, edits);
    onEdits(result.edits);
    setPicked(result.picked);
    setSkipped(result.skipped);
    // 按钮跟着就灰了，焦点回到列表里刚才那一行（不然键盘要从头来）
    focusRow(stop, true);
  };
  // 只画着看得见的几十行：要去的那行先滚进眼里（still 是不挪，没画着就算了），画出来再把焦点放上去
  const focusRow = (index: number, still = false) => {
    const to = Math.max(0, Math.min(shown.length - 1, index));
    setStop(to);
    const row = shown[to];
    if (!row) return;
    const at = () => list.current?.querySelector<HTMLElement>(`[data-index="${to}"] > .tidy-row-main`);
    if (!still) long.current?.reveal(row.key);
    const now = at();
    if (now || still) now?.focus({ preventScroll: true });
    else requestAnimationFrame(() => at()?.focus({ preventScroll: true }));
  };
  const onView = (eye: number) => setStop((now) => (now < eye || now > eye + NEAR ? eye : now));
  const key = (event: KeyboardEvent<HTMLElement>, index: number) => {
    if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
      event.preventDefault();
      const to = index + (event.key === 'ArrowDown' ? 1 : -1);
      if (event.shiftKey && shown[to]) pick(pickRange(shown, shown[index]!.key, shown[to]!.key, picked));
      focusRow(to);
    } else if (event.key === 'a' && event.metaKey) {
      event.preventDefault();
      if (active) pick(toggleAll(shown, picked));
    }
  };

  return (
    <div className="sheet-stage tidy-stage">
      <Segmented
        surface="block"
        label="看哪一类"
        value={kind}
        onChange={show}
        options={KINDS.map((one) => ({
          value: one,
          label: KIND_NAME[one],
          count: countOf(differences, one),
        }))}
      />
      <p className="tidy-note">{KIND_NOTE[kind]}</p>
      <div className="tidy-tools">
        {active ? (
          <CheckRow className="tidy-all" kind="inline" checked={all} disabled={!shown.length} onChange={() => pick(toggleAll(shown, picked))}>
            {`全选 ${shown.length} 条`}
          </CheckRow>
        ) : (
          <span className="tidy-total">{`共 ${shown.length} 条`}</span>
        )}
        <span className="tidy-gap" />
        <Select
          label="来源"
          value={source}
          onChange={setSource}
          options={[{ value: ALL, label: '全部来源' }, ...sources.map((one) => ({ value: one.id, label: one.name }))]}
        />
        <Select
          label="类型"
          value={part}
          onChange={(next) => setPart(next as Part | typeof ALL)}
          options={[{ value: ALL, label: '全部类型' }, ...parts.map((one) => ({ value: one, label: PART_NAME[one] }))]}
        />
      </div>
      <div ref={list} className="tidy-list" role="group" aria-label={KIND_NAME[kind]}>
        {shown.length === 0 && <EmptyState icon="checkCircle" title={ofKind.length ? '没有符合筛选条件的内容' : KIND_EMPTY[kind]} />}
        {shown.length > 0 && (
          <LongList
            key={place}
            ref={long}
            rows={shown}
            rowKey={(one) => one.key}
            estimate={() => rowHeight}
            place={place}
            fromStart
            label={KIND_NAME[kind]}
            onView={onView}
            renderRow={(one, index) => {
              const choice = choiceOf(one, edits);
              const failed = failedOf(one, edits);
              const on = picked.has(one.key);
              return (
                <li className="tidy-row" data-picked={on || undefined} data-index={index}>
                  <button
                    type="button"
                    className="tidy-row-main part-focus"
                    role={active ? 'checkbox' : undefined}
                    aria-checked={active ? on : undefined}
                    tabIndex={index === stop ? 0 : -1}
                    data-readonly={active ? undefined : ''}
                    onFocus={() => setStop(index)}
                    onKeyDown={(event) => key(event, index)}
                    onClick={(event) => {
                      if (!active) return;
                      pick(event.shiftKey ? pickRange(shown, last, one.key, picked) : toggleOne(one.key, picked));
                      setLast(one.key);
                      setStop(index);
                    }}
                  >
                    {active && <CheckBox checked={on} />}
                    <DiffText one={one} now={now} names={names} problem={problemText(one)} />
                  </button>
                  {choice && (
                    <span className="tidy-choice" data-choice={failed ? 'failed' : choice}>
                      <Tag
                        icon={failed ? 'alert' : CHOICE_ICON[choice]}
                        onRemove={() => onEdits(undecide(one, edits))}
                        removeLabel={`取消：${CHOICE_NAME[kind][choice]}`}
                      >
                        {failed ? FAILED_NAME : CHOICE_NAME[kind][choice]}
                      </Tag>
                    </span>
                  )}
                </li>
              );
            }}
          />
        )}
      </div>
      {active && (
        <div className="tidy-bar">
          <span className="tidy-bar-text" role="status">
            {barText(sum, skipped)}
          </span>
          {choicesOf(kind).map((choice) => (
            <Button key={choice} size="sm" variant={choice === 'delete' ? 'danger' : 'secondary'} disabled={!sum.count} onClick={() => settle(choice)}>
              {CHOICE_NAME[kind][choice]}
            </Button>
          ))}
        </div>
      )}
    </div>
  );
}
