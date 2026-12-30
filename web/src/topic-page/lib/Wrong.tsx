// 查下来有误的几句单拎在正文前面：划掉的字，下面写错在哪。多了先只列头一句，其余收成一行，不然一打开满眼都是划掉的字。
import { useLayoutEffect, useRef, type ReactNode } from 'react';
import type { Claim } from '../../bridge';
import { Icon } from '../../icons';
import { MARK_WORDS } from './ClaimMark';
import { keepFoot } from './fold/folding';
import { Grow } from './fold/Grow';
import type { Picking } from './Say';
import { Spelled } from './Spelled';
import { lookOf } from './steps/steps';
import './rows/rows.css';

/** 一共这么多句以内的全列着；再多就先列 FIRST 句 */
const FULL = 2;
const FIRST = 1;

/** 收着的时候看不到的几句。一步步看时全列着：那时看的就是哪一步带来了什么 */
export const tuckedIn = (wrong: readonly Claim[]): readonly Claim[] => (wrong.length > FULL ? wrong.slice(FIRST) : []);

interface WrongProps extends Pick<Picking, 'picked' | 'fresh' | 'onPick'> {
  claims: readonly Claim[];
  open: boolean;
  /** 马上要滑到收着的那一句：直接摆好，不慢慢长 */
  still: boolean;
  onToggle(): void;
  /** 窗口窄、依据没地方放旁边时，放在下面 */
  under: ReactNode;
}

export function Wrong({ claims, open, still, picked, fresh, under, onPick, onToggle }: WrongProps) {
  const tucked = fresh ? [] : tuckedIn(claims);
  const list = useRef<HTMLUListElement>(null), more = useRef<HTMLDivElement>(null), was = useRef<DOMRect | null>(null);
  useLayoutEffect(() => {
    if (was.current && !open) keepFoot(more.current!, was.current);
    was.current = null;
  }, [open]);
  const toggle = () => {
    // 从头一句到这颗按钮：收起来以后按钮留在鼠标底下，下面正读着的字也不动
    const { left, top } = list.current!.getBoundingClientRect(), { right, bottom } = more.current!.getBoundingClientRect();
    was.current = new DOMRect(left, top, right - left, bottom - top);
    // 点着的那句正要收起来：旁边的依据换成还露着的头一句的
    if (open && tucked.some((one) => one.id === picked)) onPick({ claim: claims[0]!.id, spot: 'wrong.0' });
    onToggle();
  };
  if (!claims.length) return null;
  return (
    <>
      <ul className="tp-wrong" ref={list}>
        {claims.map((claim, i) => (
          <Grow as="li" key={claim.id} show={open || !tucked.includes(claim)} still={still}>
            <button
              type="button"
              className="part-focus"
              aria-pressed={picked === claim.id}
              aria-label={`${MARK_WORDS.wrong}：${claim.text}，${claim.why}`}
              onClick={() => onPick({ claim: claim.id, spot: `wrong.${i}` })}
            >
              {/* 绿底和牵线只跟着字 */}
              <s data-claim={claim.id} data-spot={`wrong.${i}`} data-fresh={lookOf([claim.id], fresh)}>
                <Spelled text={claim.text} />
              </s>
              <span><Spelled text={claim.why} /></span>
            </button>
          </Grow>
        ))}
      </ul>
      {under}
      {tucked.length > 0 && (
        <div className="tp-gone" ref={more}>
          <button type="button" className="tp-row-act part-focus" aria-expanded={open} onClick={toggle}>
            {open ? '收起' : `还有 ${tucked.length} 句有误`}
            <Icon name="chevronD" size="sm" />
          </button>
        </div>
      )}
    </>
  );
}
