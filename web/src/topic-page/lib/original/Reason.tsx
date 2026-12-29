// 原文上一处批注的理由：站不站得住、为什么，写进了哪一面，查过哪几处。整块点得着，和字上那一处是一回事。
import type { MouseEvent } from 'react';
import type { OriginalNote } from '../../../bridge';
import { Icon } from '../../../icons';
import { ClaimMarkIcon, STANDING_WORDS } from '../ClaimMark';
import { withDates } from '../prose';
import { ROLE_WORDS, sitesOf } from '../sites';
import { Spelled } from '../Spelled';

interface ReasonProps {
  /** 第几处 */
  nth: number;
  note: OriginalNote;
  /** 从哪个主题看的：写进别的主题的，写那个主题的名字 */
  topic: string | undefined;
  now: Date;
  /** 去主题页，落到那一句 */
  onOpenTopic(topic: string, claim: string): void;
  onOpenUrl(url: string): void;
}

export function Reason({ nth, note, topic, now, onOpenTopic, onOpenUrl }: ReasonProps) {
  const go = (act: () => void) => (event: MouseEvent) => {
    event.stopPropagation();
    act();
  };
  return (
    <div className="or-note" data-note={nth} data-mark={note.mark}>
      <header>
        <ClaimMarkIcon mark={note.mark} />
        <b>{STANDING_WORDS[note.mark]}</b>
        <button type="button" className="part-focus" title={note.unused ?? undefined} onClick={go(() => onOpenTopic(note.topic.id, note.claim))}>
          {note.unused !== null ? '未写入正文' : `写进「${note.topic.id === topic ? note.facet : note.topic.name}」`}
        </button>
      </header>
      {note.why && <p><Spelled text={withDates(note.why, now)} /></p>}
      {sitesOf([{ id: note.claim, checked: note.checked }]).all.map(({ key, name, role, urls }) => (
        <button key={key} type="button" className="tp-from part-focus" title={urls[0]} onClick={go(() => onOpenUrl(urls[0]!))}>
          <Icon name="globe" size="sm" />
          <span>{name}</span>
          <time>{role && ROLE_WORDS[role]}</time>
        </button>
      ))}
    </div>
  );
}
