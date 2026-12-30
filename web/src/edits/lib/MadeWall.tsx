// 新建的一类：图标、名字、收什么，名字不对能标注；下面是放进去的几条，一条一格图；没有图的把字写在格子里。
import { Icon } from '../../icons';
import { thumbOf } from '../../item-list';
import { Picture } from '../../parts';
import { NoteLine } from './NoteLine';
import { PathName } from './PathName';
import type { EditPageProps, RowProps } from './props';
import type { Shelf } from './readEdits';
import { rowData } from './rows';
import type { Shelves } from './shelves';
import { titleOf, whoOf } from './titleOf';
import { NoteButton, Turn } from './Turn';

export interface MadeWallProps {
  feed: EditPageProps['feed'];
  shelf: Shelf;
  look: ReturnType<Shelves['look']>;
  rows: readonly (RowProps & { key: number })[];
  running: boolean;
}

export function MadeWall({ feed, look, shelf: { made }, rows, running }: MadeWallProps) {
  return (
    <section className="ed-made">
      <header data-edit-spot={made?.id}>
        <span className="ed-made-icon"><Icon name={look.icon} size="lg" /></span>
        <div data-content=""><h2><PathName {...look} /></h2>{made?.why && <p>{made.why}</p>}</div>
        {made && !running && <span className="ed-acts"><NoteButton {...{ feed }} row={made} title={look.name} /></span>}
      </header>
      {made && <NoteLine as="div" feed={feed} rows={[made]} />}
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
      <div className="ed-cap"><b data-content="">{thumb ? title : whoOf(item)}</b><Turn {...{ feed, title }} rows={[row]} /></div>
      <NoteLine as="div" feed={feed} rows={[row]} />
    </li>
  );
}
