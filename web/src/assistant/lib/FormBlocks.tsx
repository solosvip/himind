// 助手摆出来等用户过目的一屏（助手第 18 张）：一块一块，都是点一下就行。为什么收、放哪一类（助手先改好，胶囊点一下去掉、再点加上）、
// 以后做什么事用得上（推荐的只写「推荐」，不替他勾上）、为这件事从收藏里补上的（勾着的才写进去，右边点开看原文）、
// 几条都没讲到的、写成哪几页。点了哪一件，下面三块跟着换。
// 点了哪几样记在 formPicks.ts；交出去在打字那一行（AskBar.tsx），这里没有按钮。
import type { AssistantForm, AssistantRef, FormBlock, FormChoice, FormItem } from '../../bridge';
import { Icon } from '../../icons';
import { AddTag, CheckRow, openMenu, RowButton, Tag } from '../../parts';
import { iconOf } from './AnswerText';
import { press, shownOf, useFilled } from './formPicks';
import './form.css';

export interface FormBlocksProps {
  form: AssistantForm;
  here(ref: AssistantRef): boolean;
  onOpen(ref: AssistantRef, quote: string | undefined): void;
}

type Labels = Extract<FormBlock, { kind: 'labels' }>;

export function FormBlocks({ form, here, onOpen }: FormBlocksProps) {
  const filled = useFilled(form), blocks = shownOf(form, filled), labels = blocks.filter((one): one is Labels => one.kind === 'labels');
  const on = (block: FormBlock) => filled.picks[block.id] ?? [], toggle = (block: FormBlock) => (id: string) => press(form, block, id);
  return (
    <div className="ask-form">
      {labels.length > 0 && (
        <div className="ask-refs ask-labels">
          {labels.map((one) => <LabelRow key={one.id} block={one} on={on(one)} onToggle={toggle(one)} />)}
        </div>
      )}
      {blocks.map((block) => block.kind !== 'labels' && (
        <section key={block.id} role="group" aria-label={block.title} data-kind={block.kind}>
          <h4>{block.title}</h4>
          <ul className="ask-refs">
            {block.kind === 'choices' && block.choices.map((one) => (
              <ChoiceRow key={one.id} one={one} on={on(block).includes(one.id)} onToggle={() => toggle(block)(one.id)} />
            ))}
            {block.kind === 'items' && block.items.map((one) => (
              <ItemRow key={one.id} one={one} on={on(block).includes(one.id)} here={here(one.ref)} onToggle={() => toggle(block)(one.id)} onOpen={onOpen} />
            ))}
            {block.kind === 'gaps' && block.gaps.map(({ text }) => <li key={text} className="ask-gap" data-content="">{text}</li>)}
            {block.kind === 'pages' && block.pages.map(({ id, title, note }) => (
              <li key={id} className="ask-page" data-content=""><Icon name="ginkgo" size="md" /><b>{title}</b>{note && <small>{note}</small>}</li>
            ))}
          </ul>
        </section>
      ))}
    </div>
  );
}

/** 一行胶囊：助手怎么想的写在上面，下面标着的是强调色；没列出来的在「＋」里挑 */
function LabelRow({ block: { title, note, labels, others }, on, onToggle }: { block: Labels; on: readonly string[]; onToggle(id: string): void }) {
  const shown = [...labels, ...others.filter((one) => on.includes(one.id))], rest = others.filter((one) => !on.includes(one.id));
  return (
    <div className="ask-label" role="group" aria-label={title}>
      <span>{title}</span>
      <div>
        {note && <p data-content="">{note}</p>}
        <div className="ask-tags">
          {shown.map(({ id, text }) => <Tag key={id} pressed={on.includes(id)} onClick={() => onToggle(id)}>{text}</Tag>)}
          {rest.length > 0 && (
            <AddTag onClick={({ currentTarget }) => openMenu(currentTarget, rest.map(({ id, text }) => ({ label: text, onSelect: () => onToggle(id) })))}>
              其他{title}
            </AddTag>
          )}
        </div>
      </div>
    </div>
  );
}

function ChoiceRow({ one: { text, makes, note, suggested }, on, onToggle }: { one: FormChoice; on: boolean; onToggle(): void }) {
  return (
    <li>
      <CheckRow className="ask-pick" checked={on} onChange={onToggle}>
        <span className="ask-pick-words">
          <b>{text}</b>
          {(makes || note) && <small>{makes && <i>写成{makes}</i>}{note}</small>}
        </span>
        {suggested && <em className="ask-pick-tip">推荐</em>}
      </CheckRow>
    </li>
  );
}

const RELATIONS = { adds: '补充', against: '说法相反', same: '差不多', aside: '关系不大' } as const;

function ItemRow({ one: { ref, relation, note }, on, here, onToggle, onOpen }: {
  one: FormItem; on: boolean; here: boolean; onToggle(): void; onOpen: FormBlocksProps['onOpen'];
}) {
  return (
    <li className="ask-with" data-off={!on || undefined}>
      <CheckRow className="ask-pick" checked={on} onChange={onToggle}>
        <span className="ask-pick-words" data-content="">
          <b><Icon name={iconOf(ref)} size="sm" /><span>{ref.title}</span>{ref.author && <small>{ref.author}</small>}</b>
          <small><i data-relation={relation}>{RELATIONS[relation]}</i>{note}</small>
        </span>
      </CheckRow>
      <RowButton icon="chevronR" label={here ? '正在看' : `打开「${ref.title}」`} disabled={here} onClick={() => onOpen(ref, undefined)} />
    </li>
  );
}
