// 替他点的几样（助手第 13、14 张，docs/adr/0031），答的话下面一行一样：等着他点的写为什么要他点，右边「取消」「执行」；在做的能停；
// 做好的撤得了就能撤；没做成的写原因；带他去的地方整行能点，走开了再去也是点它。
// 点了一下，回话来之前那几颗先按不动：连点两下后台只认头一下，第二下会回一句「已处理过」。
import { useRef, useState } from 'react';
import type { AssistantDeed, AssistantGoing, DeedChoice } from '../../bridge';
import { Icon, type IconName } from '../../icons';
import { Button, StatusDot } from '../../parts';
import { sourceById } from '../../sources';

export interface DeedRowsProps {
  deeds: readonly AssistantDeed[];
  onPick(deed: AssistantDeed, choice: DeedChoice): Promise<void>;
  onGoing(going: AssistantGoing): void;
}

export const DeedRows = ({ deeds, onPick, onGoing }: DeedRowsProps) => (
  <ul className="ask-refs">
    {deeds.map((one) => (
      <li key={one.id}>{one.going ? <GoRow title={one.title} going={one.going} onGoing={onGoing} /> : <DeedRow deed={one} onPick={onPick} />}</li>
    ))}
  </ul>
);

const MARKS = { waiting: 'info', done: 'checkCircle', failed: 'alert', declined: 'xCircle', undone: 'undo' } as const;
const SAID = { doing: '正在处理', done: '已完成', failed: '未完成', declined: '已取消', undone: '已撤销' } as const;

function DeedRow({ deed, onPick }: Pick<DeedRowsProps, 'onPick'> & { deed: AssistantDeed }) {
  const { state, title, detail, problem, undoable } = deed, [picking, setPicking] = useState(false);
  // 变灰要等画面更新，两下挨得太近时第二下还点得进来：当场就记住
  const picked = useRef(false);
  const button = (choice: DeedChoice, label: string, primary = false) => (
    <Button variant={primary ? 'primary' : 'secondary'} size="sm" disabled={picking} onClick={() => {
      if (picked.current) return;
      picked.current = true;
      setPicking(true);
      void onPick(deed, choice).finally(() => {
        picked.current = false;
        setPicking(false);
      });
    }}>{label}</Button>
  );
  const under = state === 'waiting' ? detail : state === 'failed' ? problem : null;
  return (
    <div className="ask-deed" data-state={state}>
      <span className="ask-deed-mark">{state === 'doing' ? <StatusDot state="running" /> : <Icon name={MARKS[state]} size="md" />}</span>
      <span className="ask-deed-words"><b>{title}</b>{under && <small>{under}</small>}</span>
      {state !== 'waiting' && !under && !undoable && <small>{SAID[state]}</small>}
      {state === 'waiting' && <>{button('cancel', '取消')}{button('run', '执行', true)}</>}
      {state === 'doing' && button('stop', '停止')}
      {undoable && button('undo', '撤销')}
    </div>
  );
}

function GoRow({ title, going, onGoing }: Pick<DeedRowsProps, 'onGoing'> & { title: string; going: AssistantGoing }) {
  return (
    <button type="button" className="ask-ref part-focus" onClick={() => onGoing(going)}>
      <Icon name={iconOf(going)} size="md" />
      <span className="ask-ref-title">{title}</span>
      <Icon name="chevronR" size="sm" />
    </button>
  );
}

const PAGES: Partial<Record<string, IconName>> = { 设置: 'gear', 知识库: 'ginkgo', 提示词: 'prompt', 收件箱: 'inbox', 助手: 'reply' };
const REFS = { topic: 'ginkgo', entry: 'library', prompt: 'prompt', report: 'doc', edit: 'pencil', web: 'globe', item: 'page' } as const;
function iconOf({ how, page, ref }: AssistantGoing): IconName {
  if (how !== 'here') return how === 'browser' ? 'external' : 'folder';
  const source = sourceById(page?.source ?? ref?.source ?? '');
  return source?.icon ?? (page ? PAGES[page.source] : ref && REFS[ref.kind]) ?? 'page';
}
