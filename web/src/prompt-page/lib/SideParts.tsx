// 一条提示词字这一边的几样，有画面的（UnfoldSide）和文字那一类（UnfoldText）展开的那块共用：
// 出处那一行、标星、更多、按钮那一排、全文那个框。各占多大、怎么滚由它们自己排。
// 外文的在按钮那一排里换着看原文和中文（FaceSwitch），全文跟着换（FaceTurn）。
// 在废纸篓里的只能看、复制：不出标星和「填写」，换成放回、彻底删除。
import { useLayoutEffect, useMemo, useRef, type ReactNode, type RefObject, type UIEvent } from 'react';
import type { Prompt } from '../../bridge';
import { Button, RowButton, useNow } from '../../parts';
import { bundleOf, faceOf, hasFaces, slotNames, type Fills } from '../../prompts';
import { dateText } from '../../shared';
import { useKeyText } from '../../shortcuts';
import { Copied } from './Copied';
import { FaceSwitch } from './FaceSwitch';
import { FaceTurn } from './FaceTurn';
import { originOf } from './promptMenu';
import { PromptText, type PromptTextProps } from './PromptText';
import { References } from './References';
import { isCode } from './textPieces';
import type { PromptActs as Acts } from './usePromptActs';
import { fadeEdges } from './wordColumns';
import './promptWords.css';
import './sideParts.css';

const HEARD = { picture: '识别自图片', video: '识别自视频' };

/** 从哪来：作者（点了打开原收藏）、哪天的 */
export function PromptOrigin({ prompt, onItem }: { prompt: Prompt; onItem(prompt: Prompt): void }) {
  const now = useNow(60_000), { label, gone } = originOf(prompt), author = prompt.author || '原收藏';
  return (
    <>
      <span>
        {gone ? <span className="prompt-from" data-tip={label}>{author}</span> : (
          <button type="button" className="prompt-from part-focus" data-tip={label} onClick={() => onItem(prompt)}>
            {author}
          </button>
        )}
      </span>
      <span>{dateText(prompt.published ?? prompt.saved, now)}</span>
    </>
  );
}

export interface PromptMetaProps {
  prompt: Prompt;
  /** 模型后面的几样（比例、几秒、多少字） */
  facts: readonly string[];
  onItem(prompt: Prompt): void;
  /** 它在哪个合集里，点了去：搜着、筛着时才写，平时看得见它就在里面。废纸篓里的只写名字 */
  onHome: ((prompt: Prompt) => void) | null;
}

/** 出处那一行 */
export function PromptMeta({ prompt, facts, onItem, onHome }: PromptMetaProps) {
  const { model, collection, heard, trashed } = prompt;
  return (
    <p className="prompt-meta">
      {model && <span>{model}</span>}
      {facts.map((one) => <span key={one}>{one}</span>)}
      <PromptOrigin prompt={prompt} onItem={onItem} />
      {heard && <span>{HEARD[heard]}</span>}
      {(onHome || trashed) && bundleOf(prompt) !== null && (
        <span>
          {onHome
            ? <button type="button" className="prompt-from part-focus" data-tip="查看合集" onClick={() => onHome(prompt)}>{collection}</button>
            : <span className="prompt-from">{collection}</span>}
        </span>
      )}
    </p>
  );
}

export function PromptStar({ prompt, onStar }: { prompt: Prompt; onStar(prompt: Prompt): void }) {
  const key = useKeyText();
  if (prompt.trashed) return null;
  return (
    <RowButton icon={prompt.starred ? 'starFill' : 'star'} label={prompt.starred ? '取消标星' : '标星'} shortcut={key('star')} tone="star"
      pressed={prompt.starred} onClick={() => onStar(prompt)} />
  );
}

/** 和右键是同一份菜单 */
export function PromptMore({ prompt, onMore }: { prompt: Prompt; onMore: Acts['onMore'] }) {
  return <RowButton icon="more" label="更多" data-prompt-more="" onClick={(event) => onMore(prompt, event.currentTarget)} />;
}

export interface PromptActsProps extends Pick<Acts, 'onPutBack' | 'onRemove' | 'onFace' | 'translating'> {
  prompt: Prompt;
  fills: Fills;
  /** 刚复制过 */
  said: boolean;
  onCopy(): void;
  /** 「填写」：到头一处能改的 */
  onFill(): void;
  /** 「清除填写」 */
  onUnfill(): void;
  /** 排在几颗按钮后面、参考图前面的 */
  children?: ReactNode;
  /** 前几步能做出几张图来 */
  made?: number;
}

export function PromptActs({ prompt, fills, said, onCopy, onFill, onUnfill, onPutBack, onRemove, onFace, translating, children, made }: PromptActsProps) {
  const places = slotNames(prompt).length, row = useRef<HTMLDivElement>(null);
  useLayoutEffect(() => tighten(row.current!));
  return (
    <div ref={row} className="prompt-acts">
      <Button variant="primary" className="prompt-copy" data-main="" onClick={onCopy}>
        <Copied said={said} quiet />
        <span>{said ? '已复制' : <>复制<span>提示词</span></>}</span>
      </Button>
      {prompt.trashed ? (
        <>
          <Button onClick={() => onPutBack(prompt)}>放回</Button>
          <Button variant="danger" onClick={() => onRemove(prompt)}>彻底删除</Button>
        </>
      ) : (
        <>
          {places > 0 && <Button data-fill="" onClick={onFill}>{`填写 ${places} 处`}</Button>}
          {Object.keys(fills).length > 0 && <Button data-unfill="" onClick={onUnfill}>清除填写</Button>}
        </>
      )}
      {hasFaces(prompt) && <FaceSwitch prompt={prompt} translating={translating} onFace={onFace} />}
      {children}
      <References prompt={prompt} made={made} />
    </div>
  );
}

/** 按钮那一排在一行里排不下，照这个先后一样样收紧（写在 data-tight 上，样子在 sideParts.css）：
 * 填过的不出「填写」，按钮写短，收掉换着看的那颗，挨近些 */
const TIGHTER = ['fill', 'short', 'face', 'near'];
/** 为了让标星和更多也待在这一行，最多收到「按钮写短」；还不行就让它们折下去 */
const FOR_MARKS = 2;

/** 开始填了、多出「清除填写」了，按钮都还是一行，全文不上下跳。参考图照旧可以折到下一行 */
function tighten(row: HTMLElement) {
  const all = [...row.children].filter((one): one is HTMLElement => !one.matches('.prompt-need, .prompt-refs'));
  const own = all.filter((one) => !one.matches('.prompt-marks')), middle = (one: HTMLElement) => Math.round(one.offsetTop + one.offsetHeight / 2);
  const inLine = (some: readonly HTMLElement[]) => new Set(some.filter((one) => one.offsetWidth > 0).map(middle)).size <= 1;
  const squeeze = (some: readonly HTMLElement[], most: number) => TIGHTER.slice(0, most + 1).some((_, n) => {
    row.dataset.tight = TIGHTER.slice(0, n).join(' ');
    return inLine(some);
  });
  row.removeAttribute('data-folded');
  if (squeeze(all, FOR_MARKS)) return;
  if (!squeeze(own, TIGHTER.length - 1)) row.dataset.tight = TIGHTER.join(' ');
  row.toggleAttribute('data-folded', !inLine(all));
}

/** 全文那个框的三层：会滚的框、排字的那一块、复制时从头扫到尾的那一长条 */
export interface BoxAt {
  box: RefObject<HTMLDivElement | null>;
  text: RefObject<HTMLDivElement | null>;
  run: RefObject<HTMLSpanElement | null>;
}

export function useBoxAt(): BoxAt {
  const box = useRef<HTMLDivElement>(null), text = useRef<HTMLDivElement>(null), run = useRef<HTMLSpanElement>(null);
  return useMemo(() => ({ box, text, run }), []);
}

export interface PromptBoxProps extends PromptTextProps {
  at: BoxAt;
  /** 视频放起来了：没放到的几段退成灰的 */
  live?: boolean;
  onCopy(): void;
  onScroll?(event: UIEvent<HTMLDivElement>): void;
  onWheel?(): void;
}

/** 点字也是复制；正在选字的、点的是能改的那几处和时间的不算 */
export function PromptBox({ at, live, onCopy, onScroll, onWheel, ...text }: PromptBoxProps) {
  const picked = useRef(''), face = faceOf(text.prompt);
  return (
    <>
      <div ref={at.box} className="prompt-box" onWheel={onWheel}
        onScroll={(event) => {
          fadeEdges(event.currentTarget);
          onScroll?.(event);
        }}>
        <div key={face} ref={at.text} className="prompt-text" data-code={isCode(text.prompt.text) || undefined} data-live={live || undefined}
          onPointerDown={() => void (picked.current = String(getSelection()))}
          onClick={(event) => {
            const own = event.target instanceof Element && event.target.closest('.prompt-slot, .prompt-clock');
            if (!own && !picked.current && !String(getSelection())) onCopy();
          }}>
          <span ref={at.run} className="prompt-run">
            <PromptText {...text} />
          </span>
        </div>
      </div>
      <FaceTurn face={face} box={at.box} text={at.text} />
    </>
  );
}

/** 搜着的时候：全文里头一处搜到的不在眼前，就滚到框的正中 */
export function toFirstHit(box: HTMLElement) {
  const hit = box.querySelector('mark, .prompt-slot[data-hit]');
  if (!hit) return;
  const its = hit.getBoundingClientRect(), all = box.getBoundingClientRect();
  if (its.top < all.top || its.bottom > all.bottom) box.scrollTop += its.top - all.top - (all.height - its.height) / 2;
}
