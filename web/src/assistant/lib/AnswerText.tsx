// 助手答的一段：话、一行一个的几点，指着哪一条的小数字；下面一样一样列出来，点了去看，正开着的写「正在看」。
import type { AssistantLine, AssistantRef } from '../../bridge';
import { Icon, type IconName } from '../../icons';
import type { Bit } from '../../shared';
import { sourceById } from '../../sources';
import { readAnswer, type Cited } from './answer';

export interface AnswerTextProps {
  line: AssistantLine;
  here(ref: AssistantRef): boolean;
  onOpen(ref: AssistantRef, quote: string | undefined): void;
}

const iconOf = ({ kind, source }: AssistantRef): IconName =>
  kind === 'item' ? (sourceById(source ?? '')?.icon ?? 'page') : ({ topic: 'ginkgo', entry: 'library', prompt: 'prompt', report: 'doc' } as const)[kind];

export function AnswerText({ line, here, onOpen }: AnswerTextProps) {
  const { parts, cited, numbered } = readAnswer(line);
  const bits = (list: readonly Bit[]) =>
    list.map((bit, at) => {
      if (bit.kind === 'text') return bit.strong ? <b key={at}>{bit.text}</b> : bit.text;
      const { ref } = cited[bit.n - 1]!;
      if (!numbered) return null;
      const name = `打开「${ref.title}」`;
      return <button key={at} type="button" className="ask-cite part-focus" aria-label={name} onClick={() => onOpen(ref, bit.quote)}>{bit.n}</button>;
    });
  return (
    <>
      {parts.map((part, at) => {
        if (part.kind === 'say') return <p key={at}>{bits(part.bits)}</p>;
        const List = part.ordered ? 'ol' : 'ul';
        return <List key={at}>{part.points.map((point, n) => <li key={n}>{bits(point)}</li>)}</List>;
      })}
      {cited.length > 0 && (
        <ul className="ask-refs">
          {cited.map((one, at) => <RefRow key={one.ref.key} one={one} n={numbered ? at + 1 : null} here={here(one.ref)} onOpen={onOpen} />)}
        </ul>
      )}
    </>
  );
}

function RefRow({ one: { ref: one, quote }, n, here, onOpen }: { one: Cited; n: number | null; here: boolean; onOpen: AnswerTextProps['onOpen'] }) {
  return (
    <li>
      <button type="button" className="ask-ref part-focus" aria-current={here || undefined} onClick={() => onOpen(one, quote)}>
        {n !== null && <span className="ask-cite">{n}</span>}
        <Icon name={iconOf(one)} size="md" />
        <span className="ask-ref-title">{one.title}</span>
        {here ? <small>正在看</small> : <>{one.author && <small>{one.author}</small>}<Icon name="chevronR" size="sm" /></>}
      </button>
    </li>
  );
}
