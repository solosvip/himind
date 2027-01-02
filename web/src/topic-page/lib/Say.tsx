// 正文里的一行：出处记号前面那一句带着标记的样子，句末一片叶子，几条收藏都说到的旁边写几条。点句子、点叶子都是选它。
// 同一句可能在页上好几处：每一处有自己的 data-spot，点的是哪一处，线就从哪一处牵出去。
import { Fragment, type MouseEvent } from 'react';
import type { Claim } from '../../bridge';
import { ClaimMarkIcon, MARK_WORDS } from './ClaimMark';
import { Redline } from './edited/Redline';
import { heldBy, type Chosen } from './plan';
import type { Line, Piece } from './prose';
import type { Ages } from './rows/ages';
import { Spelled } from './Spelled';
import { lookOf, type Fresh } from './steps/steps';

export interface Picking {
  byId: ReadonlyMap<string, Claim>;
  picked: string | null;
  /** 点中的是页上哪一处 */
  pickedAt: string | null;
  /** 一步步看时，这一步动到了哪几句；看着整页是 null */
  fresh: ReadonlyMap<string, Fresh> | null;
  /** 哪几处后面写是谁说的（verdict/bylines.ts）；不写的页是 null */
  by: ReadonlyMap<string, readonly string[]> | null;
  /** 以前是怎么说的；一步步看时、不是主题页时是 null */
  ages: Ages | null;
  onPick(chosen: Chosen): void;
  onOpenUrl(url: string): void;
}

/** 几个人各在哪天说的：一个人的名字和日子不拆到两行，太长时截名字。没有日子的只写名字 */
export const People = ({ said }: { said: readonly string[] }) => said.map((one, i) => {
  const dot = one.lastIndexOf(' · '), day = dot < 0 ? one.length : dot;
  return <span key={i} className="tp-who"><span>{one.slice(0, day)}</span>{one.slice(day)}{i < said.length - 1 && '，'}</span>;
});

/** 一行后面的小灰字：谁说的、哪天 */
export function By({ at, by }: Pick<Picking, 'by'> & { at: string }) {
  const said = by?.get(at);
  return said ? <> <small className="tp-by"><People said={said} /></small></> : null;
}

/** 行内代码不长的不折行；一整条命令那么长的照常折 */
const SHORT_CODE = 24;

export function Pieces({ pieces, onOpenUrl }: { pieces: readonly Piece[]; onOpenUrl(url: string): void }) {
  return pieces.map((piece, i) => {
    if (piece.style === 'edit') return <Redline key={i} {...piece} />;
    if (piece.style === 'bold') return <b key={i}><Spelled text={piece.text} /></b>;
    if (piece.style === 'code') {
      return (
        <code key={i} data-short={piece.text.length <= SHORT_CODE || undefined}>
          {piece.text}
        </code>
      );
    }
    if (piece.style === 'link') {
      // 用 a 不用按钮：长网址要能在中间换行
      const open = (event: MouseEvent) => {
        event.preventDefault();
        event.stopPropagation();
        onOpenUrl(piece.url!);
      };
      return (
        <a key={i} className="tp-link part-focus" href={piece.url} title={piece.url} onClick={open}>
          {piece.text}
        </a>
      );
    }
    return <Spelled key={i} text={piece.text} />;
  });
}

/** 记号指的几句；挪走了、拿掉了的不算 */
export const claimsOf = (ids: readonly string[] | null, byId: Picking['byId']): Claim[] => ids?.flatMap((id) => byId.get(id) ?? []) ?? [];

interface LeavesProps extends Pick<Picking, 'picked' | 'fresh' | 'onPick'> {
  claims: readonly Claim[];
  spot: string;
  /** 前面没有字的（代码块下面那一排）：线就牵到叶子上 */
  bare?: boolean;
}

/** 一句一片叶子 */
export function Leaves({ claims, spot, bare = false, picked, fresh, onPick }: LeavesProps) {
  return claims.map((claim) => {
    const many = heldBy(claim);
    const pick = (event: MouseEvent) => {
      event.stopPropagation();
      onPick({ claim: claim.id, spot });
    };
    return (
      <button
        key={claim.id}
        type="button"
        className="tp-mkb part-focus"
        data-mark={claim.mark}
        data-spot={spot}
        data-claim={bare ? claim.id : undefined}
        data-fresh={lookOf([claim.id], fresh)}
        aria-pressed={picked === claim.id}
        aria-label={`${MARK_WORDS[claim.mark]}：${claim.text}${many > 1 ? `，${many} 条收藏都说到` : ''}`}
        onClick={pick}
      >
        <ClaimMarkIcon mark={claim.mark} />
        {many > 1 && <i className="tp-many">{many}</i>}
      </button>
    );
  });
}

/** 整块点得着的（一格、表里一行、一件争议、一条结论），点了选它挂着的头一句：box 放在那一块上，text 放在写着名字的那几个字上。
 *  whole 是一条结论：选的是整条，别处点中了它挂着的哪一句，它不跟着亮 */
export function holding(ids: readonly string[], spot: string, { byId, picked, pickedAt, fresh, onPick }: Picking, whole = false) {
  const claims = claimsOf(ids, byId), first = claims[0];
  const on = (whole ? pickedAt === spot : claims.some((claim) => claim.id === picked)) || undefined;
  const look = lookOf(claims.map((claim) => claim.id), fresh);
  const pick = (event: MouseEvent) => {
    event.stopPropagation();
    onPick({ claim: first!.id, spot, ...(whole && { whole }) });
  };
  return {
    claims,
    box: first && { 'data-pick': '', 'data-on': on, 'data-fresh': look, onClick: pick },
    text: first && { 'data-claim': claims.map((claim) => claim.id).join(' '), 'data-spot': spot, 'data-on': on, 'data-fresh': look },
  };
}

/** 叶子坐在全角标点空着的那右半边里；末尾不是这种标点的（没写句号、英文、数字、弯引号——它照西文字体画，是窄的），叶子要让开一点，不然压在最后一个字上 */
export const SEAT = /[，。；：、？！）」』]$/;

/** at 是这一行在页上的哪一处：第几段、第几块、第几行 */
export function SayLine({ line, at, ...picking }: Picking & { line: Line; at: string }) {
  const { byId, picked, fresh, onPick, onOpenUrl } = picking;
  return line.map((run, i) => {
    const claims = claimsOf(run.claims, byId), first = claims[0];
    if (!first) return <Pieces key={i} pieces={[...run.body, ...run.tail]} onOpenUrl={onOpenUrl} />;
    const spot = `${at}.${i}`, bare = !run.body.length && !run.tail.length;
    const say = {
      className: 'tp-say',
      'data-mark': first.mark,
      'data-on': claims.some((claim) => claim.id === picked) || undefined,
      'data-fresh': lookOf(claims.map((claim) => claim.id), fresh),
      'data-edited': run.edited || undefined,
      'data-spot': spot,
      // 几个记号跟着同一句的，几个编号都写上：点中后面那个，线也牵得到这一句
      'data-claim': claims.map((claim) => claim.id).join(' '),
      onClick: (event: MouseEvent) => {
        event.stopPropagation();
        onPick({ claim: first.id, spot });
      },
    };
    return (
      <Fragment key={i}>
        {run.body.length > 0 && (
          <span {...say}>
            <Pieces pieces={run.body} onOpenUrl={onOpenUrl} />
          </span>
        )}
        {/* 一句很短、没有前半句的，底色四个角都圆（data-whole） */}
        <span className="tp-nb" data-whole={!run.body.length || undefined} data-seat={SEAT.test(run.tail.at(-1)?.text ?? '') || undefined}>
          {!bare && (
            <span {...say}>
              <Pieces pieces={run.tail} onOpenUrl={onOpenUrl} />
            </span>
          )}
          <Leaves claims={claims} spot={spot} bare={bare} picked={picked} fresh={fresh} onPick={onPick} />
        </span>
      </Fragment>
    );
  });
}
