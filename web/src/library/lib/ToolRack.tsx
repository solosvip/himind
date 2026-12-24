// 工具（拿来打开的方向）：一格一格排开，首字、名字、做什么用的；停上去右上角露出「打开」，点格子看它的条目页。
import type { EntryRow, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import type { Listing } from '../../knowledge';
import { CardWall } from '../../long-list';
import { tokenPx } from '../../parts';
import { shelved } from './Shelved';
import { initial } from './text';
import './toolRack.css';

interface Props {
  shell: WindowShell;
  listing: Listing;
  onOpen(id: string): void;
  onView(index: number): void;
}

/** 每一格一样高 */
const estimate = () => tokenPx('--kb-tool-h');

export function ToolRack({ shell, listing, onOpen, onView }: Props) {
  const { rows, sections } = shelved(listing);
  return (
    <CardWall
      className="kb-wall kb-rack"
      data={{ 'data-sections': sections ? '' : undefined }}
      rows={rows}
      rowKey={(row: EntryRow) => row.id}
      estimate={estimate}
      place={`kb/${listing.direction.id}`}
      fromStart
      label={listing.direction.name}
      sections={sections}
      onView={onView}
      renderCard={(row, _, at) => {
        const url = row.take?.url;
        return (
          <li key={at.key} className="kb-tool" style={at.style} data-card-key={at.key}>
            <button type="button" className="kb-tool-open part-focus" onClick={() => onOpen(row.id)}>
              <span className="kb-face" aria-hidden="true">
                {initial(row.title)}
              </span>
              <span className="kb-tool-say">
                <b>{row.title}</b>
                <i>{row.summary}</i>
              </span>
            </button>
            {url && (
              <button type="button" className="kb-tool-go part-focus" aria-label={`打开 ${row.title}`} title={url} onClick={() => shell.openLink(url)}>
                <Icon name="external" size="sm" />
              </button>
            )}
          </li>
        );
      }}
    />
  );
}
