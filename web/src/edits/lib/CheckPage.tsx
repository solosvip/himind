// 每日检查的一张单子（助手第 09 张，2026-12-30 用户照小样定）：哪天看的、看了什么，下面一处一行，点「改」才改。
// 正在看的边看边长，列上来的就能点；没选模型的、没有不对的，各说清楚。以前的几张（从「改动」里点过来的）没有 sheet，只剩改过的那几处。
import { useLayoutEffect, useMemo, useRef, useEffect, useSyncExternalStore } from 'react';
import type { CheckSheet, EditBatch, Item } from '../../bridge';
import { Button, EmptyState, StatusDot, useContextMenu } from '../../parts';
import { dateText } from '../../shared';
import { CheckRow } from './CheckRow';
import type { EditFeed } from './editFeed';
import { light } from './light';
import type { EditPageProps } from './props';
import { checkText, groupsOf, laterText } from './readCheck';
import { shelvesOf } from './shelves';
import './checkPage.css';

type CheckPageProps = Pick<EditPageProps, 'categories' | 'opened' | 'onOpen' | 'onSpot' | 'onMenu' | 'onModel'> & {
  feed: EditFeed;
  batch: EditBatch | null;
  sheet: CheckSheet | null;
};

export function CheckPage({ feed, batch, sheet, categories, opened, onOpen, onSpot, onMenu, onModel }: CheckPageProps) {
  const shelves = useMemo(() => shelvesOf(categories), [categories]), page = useRef<HTMLDivElement>(null), now = useMemo(() => new Date(), [batch, sheet]);
  useLayoutEffect(() => {
    feed.reveal = (id) => page.current?.querySelector(`[data-edit-item="${id}"]`)?.scrollIntoView({ block: 'nearest' });
    return () => void (feed.reveal = null);
  }, [feed]);
  const met = useSyncExternalStore(feed.met.subscribe, feed.met.get);
  useEffect(() => {
    if (!met.length) return;
    light(met);
    feed.met.set([]);
  }, [feed, met]);
  const menu = useContextMenu((at, _, target) => {
    const row = target.closest<HTMLElement>('[data-edit-item]'), item = row && feed.item(Number(row.dataset.editItem));
    if (item) onMenu(item, at, row);
  }, (target) => target.closest('[data-edit-item]') !== null);

  const running = batch?.state === 'running' || sheet?.running === true, groups = batch ? groupsOf(batch) : [];
  if (!running && !groups.length) return <Nothing {...{ batch, sheet, now, onModel }} />;
  // 又开始看了、新的一批还没来：上一张是空的，就不再写它那句「没有发现问题」
  const told = running && !groups.length && batch?.state !== 'running' ? null : batch;
  const later = told && sheet && !running && laterText(told, sheet, now);
  return (
    <div className="ed ck" ref={page} {...menu}>
      <h2 className="ck-day">{dateText(told?.beganAt ?? now, now)}</h2>
      <p className="ed-lead" role="status">
        <span>
          {running && <StatusDot state="running" />}{told ? checkText(told) : '正在检查……'}{later}
          {sheet && (!sheet.on ? '未选择模型，不再检查新内容。' : sheet.off && '自动检查已关闭。')}
        </span>
      </p>
      {groups.map(({ name, rows }) => (
        <section key={name} aria-label={name}>
          {groups.length > 1 && <h3 className="ed-h">{name}</h3>}
          <ul className="ed-list">
            {rows.flatMap((row) => {
              const item: Item | null | undefined = row.item === null ? null : feed.item(row.item);
              // 收藏已经彻底删掉的不列
              if (item === undefined) return [];
              const look = () => (item ? onOpen(item) : onSpot(row));
              return <CheckRow key={row.id} {...{ feed, row, item, shelves }} selected={item !== null && item.id === opened} onLook={look} />;
            })}
          </ul>
        </section>
      ))}
      {running && !groups.length && <div className="ed-wait" aria-hidden="true"><i /><i /><i /></div>}
    </div>
  );
}

/** 一处都没有：没选模型、没看完、没有不对的 */
function Nothing({ batch, sheet, now, onModel }: Pick<CheckPageProps, 'batch' | 'sheet' | 'onModel'> & { now: Date }) {
  if (sheet && !sheet.on) {
    return (
      <EmptyState icon="cat-checklist" title="每日检查未开启"
        note="选择模型后，每天晚上 9 点检查新存的内容，可能有误的列在这里，确认后才修改。">
        <Button variant="primary" onClick={(event) => onModel(event.currentTarget)}>选择模型</Button>
      </EmptyState>
    );
  }
  if (batch?.state === 'failed') return <EmptyState icon="alert" title="没有检查完" note={checkText(batch).replace(/^没有检查完：/, '')} />;
  const at = sheet?.checkedAt ?? batch?.beganAt, day = at ? dateText(at, now) : '', later = batch && sheet && laterText(batch, sheet, now);
  const note = later ?? (batch ? `${day}${checkText(batch)}` : day ? `${day}已检查，没有新存的内容。` : sheet?.off ? '' : '每天晚上 9 点检查一次。');
  const off = sheet?.off ? '自动检查已关闭，可在设置中打开，或点「立即检查」。' : '';
  return <EmptyState icon="cat-checklist" title="没有需要确认的内容" note={note + off} />;
}
