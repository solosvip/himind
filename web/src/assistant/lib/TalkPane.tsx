// 展开以后的上半截：最上面一条能拖，右边是以前的聊天、新对话、拉到最高、收起；下面是这段聊天说过的话，正在答的边写边出。
// 自己往下滚，滚到最后一句顶着最上面就停，长的答话从头读起；用户自己滚过的不拽回来，再说一句才又跟着走。
// 最后一句带着他可能会回的几句时，它们停在打字那一行上面、不跟着滚：话再长也一眼看得到能怎么回。
import { Fragment, memo, useLayoutEffect, useRef } from 'react';
import { linesOf, type AssistantLine } from '../../bridge';
import { Button, RowButton, StatusDot, tokenPx } from '../../parts';
import { dateText, daysFrom, hourText } from '../../shared';
import { useKeyText } from '../../shortcuts';
import { AnswerText, type AnswerTextProps } from './AnswerText';
import { doingText, isCopied } from './answer';
import { DeedRows, type DeedRowsProps } from './DeedRows';
import { FormBlocks } from './FormBlocks';
import type { useGrip } from './useGrip';

type RowActs = Omit<AnswerTextProps, 'line'> & Pick<DeedRowsProps, 'onPick' | 'onGoing'>;

export interface TalkPaneProps extends RowActs {
  lines: readonly AssistantLine[];
  /** 有收起来的几段 */
  older: boolean;
  grip: ReturnType<typeof useGrip>;
  /** 拉到了最高 */
  full: boolean;
  onFull(): void;
  onAgain(line: AssistantLine): void;
  /** 点了一句他可能会回的话 */
  onReply(words: string): void;
  onUndo(line: AssistantLine): void;
  onCopy(line: AssistantLine): void;
  onOlder(at: HTMLElement): void;
  onRenew(): void;
  onFold(): void;
}

/** 隔这么久再说的，上面写是什么时候 */
const GAP = 3_600_000;
const whenText = (at: Date, now: Date) => (daysFrom(at, now) ? `${dateText(at, now)} ${hourText(at)}` : hourText(at));

export function TalkPane({ lines, older, grip, full, onFull, onAgain, onReply, onUndo, onCopy, onOlder, onRenew, onFold, ...answer }: TalkPaneProps) {
  const log = useRef<HTMLDivElement>(null), follow = useRef(true), put = useRef(0), key = useKeyText(), now = new Date(), last = lines.at(-1);
  useLayoutEffect(() => void (follow.current = true), [last?.id]);
  useLayoutEffect(() => {
    const el = log.current;
    if (!el || !follow.current) return;
    const top = (el.lastElementChild as HTMLElement | null)?.offsetTop ?? 0;
    el.scrollTop = Math.min(el.scrollHeight - el.clientHeight, top - tokenPx('--sp-24'));
    put.current = el.scrollTop;
  });
  return (
    <div className="ask-talk">
      <header className="ask-bar" {...grip}>
        <i className="ask-grip" />
        {older && <RowButton icon="clock" label="以前的聊天" onClick={(event) => onOlder(event.currentTarget)} />}
        {lines.length > 0 && <RowButton icon="cat-edit" label="新对话" onClick={onRenew} />}
        <RowButton icon={full ? 'shrink' : 'expand'} label={full ? '恢复高度' : '拉到最高'} onClick={onFull} />
        <RowButton icon="chevronD" label="收起" shortcut={key('ask')} onClick={onFold} />
      </header>
      {lines.length > 0 && (
        <div
          ref={log}
          className="ask-log part-fade-y"
          role="log"
          aria-label="聊天"
          tabIndex={-1}
          onScroll={({ currentTarget: el }) => {
            follow.current = Math.abs(el.scrollTop - put.current) <= 1;
          }}
        >
          {lines.map((line, at) => {
            // 头一句是刚说的不写
            const since = line.askedAt.getTime() - (lines[at - 1]?.askedAt.getTime() ?? now.getTime() - GAP);
            return (
              <Fragment key={line.id}>
                {Math.abs(since) > GAP && <time className="ask-when">{whenText(line.askedAt, now)}</time>}
                <Said line={line} {...answer} {...{ onUndo, onCopy }} onAgain={line === last ? onAgain : undefined} />
              </Fragment>
            );
          })}
        </div>
      )}
      {last?.replies && last.state !== 'running' && (
        <ul className="ask-replies" aria-label="可以这样回">
          {last.replies.map((one) => <li key={one}><button type="button" className="part-focus" onClick={() => onReply(one)}>{one}</button></li>)}
        </ul>
      )}
    </div>
  );
}

interface SaidProps extends RowActs {
  line: AssistantLine;
  onUndo(line: AssistantLine): void;
  onCopy(line: AssistantLine): void;
  /** 最后一句没答成的，能再来一回。交出来的一屏没写成的不用：那一屏摆回来了，改了再交 */
  onAgain?(line: AssistantLine): void;
}

const Said = memo(function Said({ line, onAgain, onUndo, onCopy, onPick, onGoing, ...answer }: SaidProps) {
  const { said, quote, notes, state, problem, doing, undo, deeds, form, chosen } = line, running = state === 'running', copied = isCopied(line) && !form;
  return (
    <section className="ask-said">
      <div className="ask-me" data-content="">
        {quote && <q>{quote}</q>}
        {said && <p>{said}</p>}
        {notes && (
          <ol className="ask-notes">
            {notes.map(({ row, title, text }, at) => <li key={row}><b>{at + 1}</b><span><small>{title}</small>{text}</span></li>)}
          </ol>
        )}
        {chosen && (
          <dl className="ask-chosen">
            {chosen.map(({ title, texts, advised }) => (
              <div key={title}><dt>{advised ? `${title}（按推荐）` : title}</dt>{linesOf(texts).map((one) => <dd key={one}>{one}</dd>)}</div>
            ))}
          </dl>
        )}
      </div>
      <div className="ask-ai" data-content="">
        <AnswerText line={line} {...answer} />
        {deeds && <DeedRows {...{ deeds, onPick, onGoing }} />}
        {form && <FormBlocks form={form} {...answer} />}
        {running && (doing || !line.answer) && <p className="ask-doing"><StatusDot state="running" /><span>{doingText(line)}</span></p>}
        {state === 'stopped' && <p className="ask-doing">已停止</p>}
        {state === 'failed' && (
          <p className="ask-doing" data-bad="">
            <span>{problem ?? '未能回答'}</span>
            {onAgain && !chosen && <Button variant="secondary" size="sm" onClick={() => onAgain(line)}>重试</Button>}
          </p>
        )}
        {(undo === 'can' || copied) && (
          <div className="ask-acts">
            {undo === 'can' && <Button variant="secondary" size="sm" onClick={() => onUndo(line)}>撤销</Button>}
            {copied && <RowButton icon="copy" label="复制" onClick={() => onCopy(line)} />}
          </div>
        )}
        {undo === 'done' && <p className="ask-doing">已撤销修改</p>}
      </div>
    </section>
  );
});
