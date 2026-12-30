// 新建的一类：图标、名字、收什么，下面是放进去的几条，一条一格图；没有图的把字写在格子里。
import { Icon } from '../../icons';
import { thumbOf } from '../../item-list';
import { Picture } from '../../parts';
import { PathName } from './PathName';
import type { RowProps } from './props';
import type { Shelf } from './readEdits';
import { rowData } from './rows';
import type { Shelves } from './shelves';
import { titleOf, whoOf } from './titleOf';
import { Turn } from './Turn';

export function MadeWall({ look, shelf, rows }: { shelf: Shelf; look: ReturnType<Shelves['look']>; rows: readonly (RowProps & { key: number })[] }) {
  return (
    <section className="ed-made">
      <header>
        <span className="ed-made-icon"><Icon name={look.icon} size="lg" /></span>
        <div data-content=""><h2><PathName {...look} /></h2>{shelf.made?.why && <p>{shelf.made.why}</p>}</div>
      </header>
      <ul className="ed-wall">{rows.map(({ key, ...one }) => <Card key={key} {...one} />)}</ul>
    </section>
  );
}

function Card(props: RowProps) {
  const { feed, row, item, onOpen } = props, title = titleOf(item), thumb = thumbOf(item);
  return (
    <li className="ed-item ed-card" {...rowData(props)}>
      <button type="button" className="ed-shot part-focus" aria-label={title} data-words={thumb ? undefined : ''} data-content="" onClick={() => onOpen(item)}>
        {thumb ? <Picture src={thumb} alt="" /> : <span>{title}</span>}
      </button>
      <div className="ed-cap"><b data-content="">{thumb ? title : whoOf(item)}</b><Turn feed={feed} rows={[row]} /></div>
    </li>
  );
}
