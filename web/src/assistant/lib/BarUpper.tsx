// 框的上半截没展开说过的话时列什么：对得上的条件和「＋来源……」那一排、能挑的名单、搜到的几行、照正看着的能说的几句，
// 最末一行是回车以外的另一种用法（⌘↩）。停在哪一样、点了做什么由 AskBar 管，这里只管画。
import type { ReactNode } from 'react';
import { AddTag, Tag } from '../../parts';
import { KIND_NAME, suggestionName, type Kind, type Suggestion } from '../../search';
import { sourceById } from '../../sources';
import { BarRow, OptionRow, SayRow } from './BarRow';
import { suggestionKey, type Row } from './rows';
import { suggestionFace, suggestionIcon } from './suggestionLead';
import type { Other } from './ways';

export interface BarUpperProps {
  words: readonly string[];
  /** 窄到放不下的条件胶囊 */
  chips: ReactNode;
  picking: Kind | null;
  hints: readonly Suggestion[];
  adds: readonly Kind[];
  /** 正在挑哪一种（@、# 开头也算），能挑的 */
  only: Kind | null;
  options: readonly Suggestion[];
  rows: readonly Row[];
  /** 哪儿都没有 */
  none: boolean;
  /** 能说的几句 */
  says: readonly string[];
  other: Other | null;
  q: string;
  /** 停在哪一样上；挑条件时是第几个 */
  at: string | null;
  n: number;
  onStay(at: string | null, n?: number): void;
  onPick(one: Suggestion): void;
  onAdd(kind: Kind): void;
  onOpen(row: Row): void;
  onSay(text: string): void;
  onOther(): void;
}

const OTHERS = {
  ask: (q: string) => `向助手提问「${q}」`, list: (q: string) => `搜索「${q}」`, fill: (q: string) => `补充「${q}」并发送`,
} as const;
export const OTHER = 'other';
export const sayKey = (text: string) => `say-${text}`;

export function BarUpper(props: BarUpperProps) {
  const { words, chips, picking, hints, adds, only, options, rows, none, says, other, q, at, n, onStay, onPick, onAdd, onOpen, onSay, onOther } = props;
  const now = new Date();
  return (
    <>
      {(chips || hints.length > 0 || adds.length > 0) && (
        <div className="askbar-adds">
          {chips}
          {hints.map((one) => (
            <span
              key={suggestionKey(one)}
              className="askbar-hint"
              data-hi={suggestionKey(one) === at || undefined}
              data-content={one.kind === 'author' || one.kind === 'category' ? '' : undefined}
            >
              <Tag icon={suggestionIcon(one)} lead={suggestionFace(one)} keepFocus onClick={() => onPick(one)}>{suggestionName(one)}</Tag>
            </span>
          ))}
          {adds.map((kind) => <AddTag key={kind} pressed={picking === kind} keepFocus onClick={() => onAdd(kind)}>{KIND_NAME[kind]}</AddTag>)}
        </div>
      )}
      {only && (
        <div className="askbar-list" role="listbox" aria-label={KIND_NAME[only]}>
          {options.map((one, k) => (
            <OptionRow key={suggestionKey(one)} one={one} words={words} hi={k === n} onPick={() => onPick(one)} onHover={() => onStay(null, k)}
              where={one.kind === 'author' ? (sourceById(one.source)?.name ?? '') : ''} />
          ))}
          {!options.length && <p className="askbar-none">没有匹配的{KIND_NAME[only]}</p>}
        </div>
      )}
      {rows.length > 0 && (
        <div className="askbar-list" role="listbox" aria-label="搜索结果">
          {rows.map((one) => (
            <BarRow key={one.key} row={one} words={words} now={now} hi={one.key === at} onPick={() => onOpen(one)} onHover={() => onStay(one.key)} />
          ))}
        </div>
      )}
      {none && <p className="askbar-none">没有匹配的内容</p>}
      {(says.length > 0 || other) && (
        <div className="askbar-list askbar-others" role="listbox" aria-label="助手" data-tight={rows.length > 0 || none || undefined}>
          {says.map((one) => (
            <SayRow key={one} icon="reply" text={one} hi={sayKey(one) === at} onPick={() => onSay(one)} onHover={() => onStay(sayKey(one))} />
          ))}
          {other && (
            <SayRow icon={other === 'list' ? 'search' : 'reply'} text={OTHERS[other](q)} shortcut="⌘↩"
              hi={at === OTHER} onPick={onOther} onHover={() => onStay(OTHER)} />
          )}
        </div>
      )}
    </>
  );
}
