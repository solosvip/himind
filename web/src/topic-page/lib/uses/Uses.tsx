// 相关资源：看完这一页，底下列着能直接拿去用的（后台挑好的，一个拆解方向一组）。模板当场复制，工具当场打开，点名字进它自己那一页；
// 不相干的能移除，以后重写这一页也不再列。
import { useLayoutEffect, useRef, useState } from 'react';
import type { Topic, Uses as Group } from '../../../bridge';
import { directionIcon, Icon } from '../../../icons';
import { Button, LetterBadge, showToast, tokenMs } from '../../../parts';
import { HEADS } from '../outline';
import type { Run as Change } from '../useChange';
import { keepFoot } from './folding';
import { Grow } from './Grow';
import { Template } from './Template';
import './uses.css';

/** 一组先列几个 */
const FIRST = 3;

/** 展开着的几组、几段模板：点进一个条目再回来还是刚才那样，停的地方才不会变 */
const opened = new Set<string>();

function useOpened(key: string): [boolean, () => void] {
  const [open, setOpen] = useState(() => opened.has(key));
  const toggle = () => {
    if (open) opened.delete(key);
    else opened.add(key);
    setOpen(!open);
  };
  return [open, toggle];
}

interface Acts {
  /** said：复制好了说哪句话 */
  onCopy(text: string, said?: string): void;
  onOpenEntry(id: string): void;
  onOpenUrl(url: string): void;
  onRemove(id: string): void;
}

interface RowProps extends Acts {
  row: Group['rows'][number];
  use: Group['use'];
  topic: string;
  show: boolean;
}

function Row({ row, use, topic, show, onRemove, onCopy, onOpenEntry, onOpenUrl }: RowProps) {
  const [open, toggle] = useOpened(`${topic} ${row.id}`);
  const { text, url } = row.take ?? {};
  return (
    <Grow as="li" show={show}>
      <div className="tp-use-row">
        <button type="button" className="tp-use-open part-focus" onClick={() => onOpenEntry(row.id)}>
          {use === 'open' && <LetterBadge name={row.title} />}
          <span className="tp-use-say">
            <b>{row.title}</b>
            <span>{row.summary}</span>
          </span>
        </button>
        <button type="button" className="tp-use-drop part-focus" aria-label={`从相关资源中移除「${row.title}」`} onClick={() => onRemove(row.id)}>
          <small>移除</small>
        </button>
        {url && (
          <Button size="sm" icon="external" title={url} aria-label={`打开「${row.title}」`} onClick={() => onOpenUrl(url)}>
            打开
          </Button>
        )}
      </div>
      {text && <Template text={text} open={open} onToggle={toggle} onCopy={onCopy} />}
    </Grow>
  );
}

interface KindProps extends Acts {
  group: Group;
  topic: string;
  going: ReadonlySet<string>;
}

function Kind({ group, topic, going, ...acts }: KindProps) {
  const { direction, use, rows } = group;
  const [all, toggle] = useOpened(`${topic} ${direction.id}`);
  const list = useRef<HTMLUListElement>(null), was = useRef<DOMRect | null>(null);
  useLayoutEffect(() => {
    if (was.current && !all) keepFoot(list.current!, was.current);
    was.current = null;
  }, [all]);
  // 正移除的不算在头几个里：它往回收，补上来的那一个同时往外长，底下的不跟着上下跳
  const stay = rows.filter((row) => !going.has(row.id)), shown = new Set(all ? stay : stay.slice(0, FIRST));
  return (
    <Grow as="section" className="tp-use" data-use={use} show={stay.length > 0}>
      <h3>
        <Icon name={directionIcon(direction.icon)} size="sm" />
        {direction.name}
      </h3>
      <ul ref={list}>
        {rows.map((row) => (
          <Row key={row.id} row={row} use={use} topic={topic} show={shown.has(row)} {...acts} />
        ))}
      </ul>
      <Grow as="div" show={stay.length > FIRST}>
        <button
          type="button"
          className="tp-use-all part-focus"
          aria-expanded={all}
          onClick={() => {
            was.current = list.current!.getBoundingClientRect();
            toggle();
          }}
        >
          {all ? '收起' : `全部 ${stay.length} 个`}
          <Icon name="chevronD" size="sm" />
        </button>
      </Grow>
    </Grow>
  );
}

const without = (ids: ReadonlySet<string>, drop: (id: string) => boolean) => ([...ids].some(drop) ? new Set([...ids].filter((id) => !drop(id))) : ids);

export function Uses({ topic, run, ...acts }: Omit<Acts, 'onRemove'> & { topic: Pick<Topic, 'id' | 'uses'>; run: Change }) {
  /** 点了「移除」的：先从眼前收走 */
  const [going, setGoing] = useState<ReadonlySet<string>>(new Set());
  const back = (id: string) => setGoing((was) => without(was, (one) => one === id));
  // 新的一份里已经没有的不用再记：撤回以后它还要回来
  useLayoutEffect(() => {
    const here = new Set(topic.uses.flatMap((group) => group.rows.map((row) => row.id)));
    setGoing((was) => without(was, (one) => !here.has(one)));
  }, [topic.uses]);
  const remove = async (id: string) => {
    if (going.has(id)) return;
    setGoing((was) => new Set([...was, id]));
    // 收完再叫后台：它回得快，先叫的话新的一份一到，这一行没收完就没了
    await new Promise((done) => setTimeout(done, tokenMs('--t-control')));
    const done = await run({ op: 'hide', id, to: topic.id });
    if (!done.ok) return back(id);
    const undo = async () => {
      await run({ op: 'undo', turn: done.value.turn });
      back(id);
    };
    showToast('已从相关资源中移除', { actions: [{ label: '撤回', onClick: () => void undo() }] });
  };
  return (
    <Grow as="section" className="tp-uses" show={topic.uses.some((group) => group.rows.some((row) => !going.has(row.id)))}>
      <h2 data-head="uses">{HEADS.uses}</h2>
      {topic.uses.map((group) => (
        <Kind key={group.direction.id} group={group} topic={topic.id} going={going} onRemove={(id) => void remove(id)} {...acts} />
      ))}
    </Grow>
  );
}
