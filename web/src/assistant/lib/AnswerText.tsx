// 助手答的一段：话、一行一个的几点，指着哪一条的小数字；下面一样一样列出来，点了去看，正开着的写「正在看」。改了收藏、分类的，头一样是改过的那一批，正在归类的也列着。
import type { AssistantLine, AssistantRef, EditSummary } from '../../bridge';
import { Icon, type IconName } from '../../icons';
import type { Bit } from '../../shared';
import { sourceById } from '../../sources';
import { batchRef, readAnswer, type Cited } from './answer';

export interface AnswerTextProps {
  line: AssistantLine;
  here(ref: AssistantRef): boolean;
  onOpen(ref: AssistantRef, quote: string | undefined): void;
}

const ICONS = { topic: 'ginkgo', entry: 'library', prompt: 'prompt', report: 'doc', edit: 'pencil', web: 'globe' } as const;
/** 指着的一样用什么图标：收藏是它的来源 */
export const iconOf = ({ kind, source }: AssistantRef): IconName => (kind === 'item' ? (sourceById(source ?? '')?.icon ?? 'page') : ICONS[kind]);

export function AnswerText({ line, here, onOpen }: AnswerTextProps) {
  const { parts, cited, numbered } = readAnswer(line);
  const edit = line.edit && !cited.some(({ ref }) => ref.kind === 'edit' && ref.id === line.edit!.id) ? line.edit : null, batch = edit && batchRef(edit);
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
      {(batch || cited.length > 0) && (
        <ul className="ask-refs">
          {batch && (
            <RefRow one={{ ref: batch, quote: undefined }} n={null} note={madeText(edit)} icon={edit.at ? 'ginkgo' : edit.kind === 'sort' ? 'grid' : 'pencil'}
              here={here(batch)} onOpen={onOpen} />
          )}
          {cited.map((one, at) => <RefRow key={one.ref.key} one={one} n={numbered ? at + 1 : null} here={here(one.ref)} onOpen={onOpen} />)}
        </ul>
      )}
    </>
  );
}

/** 一批后面写几个字：改了几处；正在归的、一处都没改的不写 */
const madeText = ({ state, done, undone }: EditSummary) => (state === 'running' ? null : done ? `改了 ${done} 处` : undone ? '已撤销' : null);

interface RefRowProps {
  one: Cited;
  n: number | null;
  here: boolean;
  /** 不写是谁发的，写这个 */
  note?: string | null;
  icon?: IconName;
  onOpen: AnswerTextProps['onOpen'];
}

function RefRow({ one: { ref: one, quote }, n, here, note = one.author, icon = iconOf(one), onOpen }: RefRowProps) {
  return (
    <li>
      <button type="button" className="ask-ref part-focus" aria-current={here || undefined} onClick={() => onOpen(one, quote)}>
        {n !== null && <span className="ask-cite">{n}</span>}
        <Icon name={icon} size="md" />
        <span className="ask-ref-title">{one.title}</span>
        {here ? <small>正在看</small> : <>{note && <small>{note}</small>}<Icon name={one.kind === 'web' ? 'external' : 'chevronR'} size="sm" /></>}
      </button>
    </li>
  );
}
