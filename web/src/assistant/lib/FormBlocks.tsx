// 助手摆出来等用户点的一屏（助手第 18 张）：一块一块，都是点一下就行。能选的几样（推荐的只写「推荐」，不替他勾上）、
// 要一起写的收藏（勾着的才写进去，右边点开看原文）、对比的表（点表头是更在意这一样，那一列亮起来）、写进哪一页。
// 点了哪几样记在 formPicks.ts；交出去在打字那一行（AskBar.tsx），这里没有按钮。
import type { AssistantForm, AssistantRef, FormBlock, FormItem } from '../../bridge';
import { Icon } from '../../icons';
import { CheckRow, openMenu, RowButton } from '../../parts';
import { textWidth } from '../../tweet';
import { iconOf } from './AnswerText';
import { press, useFilled } from './formPicks';
import './form.css';

export interface FormBlocksProps {
  form: AssistantForm;
  here(ref: AssistantRef): boolean;
  onOpen(ref: AssistantRef, quote: string | undefined): void;
}

export function FormBlocks({ form, here, onOpen }: FormBlocksProps) {
  const { picks } = useFilled(form);
  return (
    <div className="ask-form">
      {form.blocks.map((block) => {
        const on = picks[block.id] ?? [], toggle = (id: string) => press(form, block, id);
        return (
          <section key={block.id} role="group" aria-label={block.title} data-kind={block.kind}>
            <h4>{block.title}{block.kind === 'table' && <small>点表头选择</small>}</h4>
            {block.kind === 'choices' && (
              <ul className="ask-refs">
                {block.choices.map(({ id, text, note, suggested }) => (
                  <li key={id}>
                    <CheckRow className="ask-pick" checked={on.includes(id)} onChange={() => toggle(id)}>
                      <span className="ask-pick-words"><b>{text}</b>{note && <small>{note}</small>}</span>
                      {suggested && <em className="ask-pick-tip">推荐</em>}
                    </CheckRow>
                  </li>
                ))}
              </ul>
            )}
            {block.kind === 'items' && (
              <ul className="ask-refs">
                {block.items.map((one) => (
                  <ItemRow key={one.id} one={one} on={on.includes(one.id)} here={here(one.ref)} onToggle={() => toggle(one.id)} onOpen={onOpen} />
                ))}
              </ul>
            )}
            {block.kind === 'table' && <Compared block={block} on={on} onToggle={toggle} />}
            {block.kind === 'page' && <PageRow block={block} at={on[0]} onPick={toggle} />}
          </section>
        );
      })}
    </div>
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

/** 一栏里每格都不超过这么宽（几个汉字）的，不折行：日期、数不会断成两截 */
const TIGHT = 6;

function Compared({ block: { head, columns, rows }, on, onToggle }: {
  block: Extract<FormBlock, { kind: 'table' }>; on: readonly string[]; onToggle(id: string): void;
}) {
  const lit = (at: number) => on.includes(columns[at]!.id) || undefined;
  const tight = columns.map((_, at) => rows.every(({ cells }) => textWidth(cells[at]!) <= TIGHT) || undefined);
  return (
    <div className="ask-table" data-content="">
      <table>
        <thead>
          <tr>
            <th scope="col">{head}</th>
            {columns.map(({ id, text }, at) => (
              <th key={id} scope="col" data-on={lit(at)} data-tight={tight[at]}>
                <button type="button" className="part-focus" aria-pressed={on.includes(id)} onClick={() => onToggle(id)}>{text}</button>
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.map(({ name, cells }) => (
            <tr key={name}>
              <th scope="row">{name}</th>
              {cells.map((cell, at) => <td key={columns[at]!.id} data-on={lit(at)} data-tight={tight[at]}>{cell}</td>)}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

function PageRow({ block: { pages }, at, onPick }: { block: Extract<FormBlock, { kind: 'page' }>; at: string | undefined; onPick(id: string): void }) {
  const now = pages.find((one) => one.id === at) ?? pages[0]!;
  const words = <><Icon name="ginkgo" size="md" /><span className="ask-ref-title">{now.title}</span><small>{now.note}</small></>;
  if (pages.length === 1) return <div className="ask-refs ask-page" data-content=""><div className="ask-ref">{words}</div></div>;
  return (
    <div className="ask-refs ask-page" data-content="">
      <button type="button" className="ask-ref part-focus" aria-haspopup="menu" onClick={({ currentTarget }) =>
        openMenu(currentTarget, pages.map(({ id, title, note }) => ({
          label: title, detail: note, radio: true, checked: id === now.id, onSelect: () => onPick(id),
        })))}>
        {words}
        <Icon name="chevronD" size="sm" />
      </button>
    </div>
  );
}
