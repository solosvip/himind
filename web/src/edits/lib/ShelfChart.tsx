// 右边那一栏：每一类原来几条、现在几条。灰的是原来的，蓝的是新放进去的，浅灰的是拿出去的；最上面是尚未归类还剩几条。
// 正在归的照侧栏的顺序排，归完了新建的、多得最多的往上走，滑过去。
import { useLayoutEffect, useMemo, useRef } from 'react';
import type { Category } from '../../bridge';
import { Icon } from '../../icons';
import { animate, tokenMs, tokenText } from '../../parts';
import type { EditFeed } from './editFeed';
import { PathName } from './PathName';
import { chartOf, type Bar } from './readEdits';
import { shelvesOf, type Shelves } from './shelves';
import { useEdit } from './useEdit';
import '../../styles/editPage.css';
import './edits.css';

export function ShelfChart({ feed, categories }: { feed: EditFeed; categories: readonly Category[] }) {
  const { batch } = useEdit(feed), shelves = useMemo(() => shelvesOf(categories), [categories]);
  const chart = useMemo(() => batch && chartOf(batch, shelves.order, batch.state === 'running'), [batch, shelves]);
  const list = useRef<HTMLUListElement>(null), tops = useRef(new Map<string, number>());
  // 排的先后变了：每一条从原来的地方滑过去
  useLayoutEffect(() => {
    const was = tops.current, now = new Map<string, number>();
    const timing = { duration: tokenMs('--t-layout'), easing: tokenText('--ease-layout') };
    for (const row of list.current?.children ?? []) {
      const { dataset, offsetTop } = row as HTMLElement, key = dataset.key!, from = was.get(key);
      now.set(key, offsetTop);
      if (from !== undefined && from !== offsetTop) animate(row, [{ transform: `translateY(${from - offsetTop}px)` }, { transform: 'none' }], timing);
    }
    tops.current = now;
  }, [chart]);
  if (!chart) return null;
  return (
    <div className="ed-chart">
      {chart.unsorted && (
        <p className="ed-big">
          <span>尚未归类</span><b>{chart.unsorted.was}</b><Icon name="arrowRight" size="md" /><b data-to="">{chart.unsorted.now}</b>
        </p>
      )}
      <ul ref={list}>{chart.bars.map((bar) => <BarRow key={bar.key} {...{ bar }} most={chart.most} look={shelves.look(bar.place)} />)}</ul>
    </div>
  );
}

function BarRow({ bar: { key, was, now, made, gone }, most, look }: { bar: Bar; most: number; look: ReturnType<Shelves['look']> }) {
  const long = (n: number) => ({ width: `${(n / most) * 100}%` }), kept = Math.min(was, now);
  return (
    <li data-key={key}>
      <Icon name={look.icon} size="md" />
      <span className="ed-bar-name"><span data-content=""><PathName {...look} /></span>{made && !gone && <em>新建</em>}</span>
      <span className="ed-bar" aria-hidden="true">
        {kept > 0 && <i style={long(kept)} />}
        {now !== was && <i data-way={now > was ? 'in' : 'out'} style={long(Math.abs(now - was))} />}
      </span>
      <span className="ed-bar-n">{now !== was && <>{was}<Icon name="arrowRight" size="sm" /></>}<b>{now}</b></span>
    </li>
  );
}
