// 主题页上刚改过的一处旁边那张小卡：为什么改、凭哪条收藏的哪句原话，下面标注、撤销；撤了的只剩「再改一次」。
// 旧的字平常画在句子里；那儿画不出来的（页上没照原样写着它），写在这里。
import type { AssistantRef, EditRow } from '../../bridge';
import { Icon } from '../../icons';
import { Button } from '../../parts';
import { sourceById } from '../../sources';
import type { EditFeed } from './editFeed';
import { NoteLine } from './NoteLine';
import { writeNote } from './notes';
import { cardText, cardTitle } from './spotText';
import '../../styles/editPage.css';
import './edits.css';
import './editedCard.css';

export interface EditedCardProps {
  feed: EditFeed;
  row: EditRow;
  /** 旧的字已经画在句子里了 */
  drawn: boolean;
  onOpen(item: AssistantRef, quote: string): void;
}

export function EditedCard({ feed, row, drawn, onOpen }: EditedCardProps) {
  const { id, kind, was, text, quote, known, mine, note } = row, off = row.state === 'undone', said = cardText(row);
  const write = () => writeNote({ batch: feed.id, row: id, title: known?.name ?? '', was: note });
  return (
    <section className="ed-said" data-edit-spot={id} data-off={off || undefined} aria-label="助手的修改">
      <h4>{cardTitle(row)}</h4>
      {!off && !drawn && kind === 'worded' && <p className="ed-said-words">{was && <s>{was}</s>}{text && <ins>{text}</ins>}</p>}
      {!off && said && <p>{said}</p>}
      {!off && mine && <p>原来是你写的</p>}
      {quote && (
        <blockquote>
          {quote.item?.author && <b>{quote.item.author}</b>}
          <p>{quote.text}</p>
          {quote.item ? (
            <button type="button" className="ed-said-from part-focus" title="查看原文" onClick={() => onOpen(quote.item!, quote.text)}>
              <Icon name={sourceById(quote.item.source ?? '')?.icon ?? 'page'} size="sm" />
              <span>{quote.item.title}</span>
            </button>
          ) : <small>这条收藏已删除</small>}
        </blockquote>
      )}
      <div className="ed-said-acts">
        {off ? <Button size="sm" onClick={() => void feed.redo([id])}>再改一次</Button> : (
          <>
            {/* 正在写的那一格不因为按下这颗就先收走 */}
            <Button size="sm" onMouseDown={(event) => event.preventDefault()} onClick={write}>标注</Button>
            <Button size="sm" onClick={() => void feed.undo([id])}>撤销</Button>
          </>
        )}
      </div>
      <NoteLine as="div" feed={feed} rows={[row]} />
    </section>
  );
}
