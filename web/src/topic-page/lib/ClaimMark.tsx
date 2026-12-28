// 一句说法的标记：五种都是同一片银杏叶——实叶、空叶、两半、划掉、银杏果；说到原话差在哪时再多两种：缺一角、断断续续一圈。
// 颜色跟着字走。
import type { ClaimMark as Mark, Standing } from '../../bridge';

export const MARK_WORDS: Record<Mark, string> = { confirmed: '已证实', single: '单一来源', disputed: '有争议', wrong: '有误', opinion: '观点' };

/** 查证下来，原来那句差在哪 */
export const FAULT_WORDS = { missing: '有遗漏', wrong: '有误', outdated: '已过时' } as const;

/** 收藏里的一句话站不站得住：树上的五种，加上差在哪的两种 */
export const STANDING_WORDS: Record<Standing, string> = { ...MARK_WORDS, ...FAULT_WORDS };
export const STANDINGS: readonly Standing[] = ['confirmed', 'single', 'missing', 'outdated', 'disputed', 'wrong', 'opinion'];

export const MARK_TIPS: Record<Standing, string> = {
  confirmed: '有原始出处，或两个互不相干的来源都这么说',
  single: '只有一处来源提到，未查到别的出处',
  disputed: '两种说法都有依据',
  wrong: '经核实有误',
  missing: '大意正确，但遗漏了重要的一点',
  outdated: '当时正确，现在情况已变化',
  opinion: '个人观点，不分对错',
};

export const MARKS = Object.keys(MARK_WORDS) as Mark[];

// 叶子的形状：叶柄在原点、叶面朝上；左右各半叶单独一条，「有争议」用
const LEAF =
  'M0 -4.6C-.8 -6.3 -2.8 -7.7 -6 -8.2C-6.3 -9.8 -5.3 -11.2 -4 -11.7C-2.8 -12.9 -1.3 -13 -.6 -12.5L0 -10.4' +
  'L.6 -12.5C1.3 -13 2.8 -12.9 4 -11.7C5.3 -11.2 6.3 -9.8 6 -8.2C2.8 -7.7 .8 -6.3 0 -4.6Z';
const HALF = (s: 1 | -1) =>
  `M0 -4.6C${s * 0.8} -6.3 ${s * 2.8} -7.7 ${s * 6} -8.2C${s * 6.3} -9.8 ${s * 5.3} -11.2 ${s * 4} -11.7` +
  `C${s * 2.8} -12.9 ${s * 1.3} -13 ${s * 0.6} -12.5L0 -10.4Z`;
// 右上角缺了一口
const BITTEN =
  'M0 -4.6C-.8 -6.3 -2.8 -7.7 -6 -8.2C-6.3 -9.8 -5.3 -11.2 -4 -11.7C-2.8 -12.9 -1.3 -13 -.6 -12.5L0 -10.4L.6 -12.5C.8 -12.7 1 -12.8 1.3 -12.8' +
  'C1.1 -11.7 1.7 -10.9 2.7 -10.9C2.5 -9.8 3.3 -9 4.3 -9.2C4.4 -8.7 4.7 -8.3 5.1 -8C2.5 -7.5 .7 -6.2 0 -4.6Z';
const STALK = 'M0 -5C.1 -3 -.2 -1.5 -1 -.2';

const line = { fill: 'none', stroke: 'currentColor', strokeWidth: 1.25, strokeLinejoin: 'round', strokeLinecap: 'round' } as const;

function shape(mark: Standing) {
  const stalk = <path d={STALK} {...line} />;
  if (mark === 'confirmed') {
    return (
      <>
        <path d={LEAF} fill="currentColor" />
        {stalk}
      </>
    );
  }
  if (mark === 'single') {
    return (
      <>
        <path d={LEAF} {...line} />
        {stalk}
      </>
    );
  }
  if (mark === 'missing') {
    return (
      <>
        <path d={BITTEN} fill="currentColor" />
        {stalk}
      </>
    );
  }
  if (mark === 'outdated') {
    return (
      <>
        <path d={LEAF} {...line} strokeLinecap="butt" strokeDasharray="2 1.5" />
        {stalk}
      </>
    );
  }
  if (mark === 'disputed') {
    return (
      <>
        <path d={HALF(-1)} transform="translate(-.7 0)" fill="currentColor" />
        <path d={HALF(1)} transform="translate(.9 0)" {...line} />
        {stalk}
      </>
    );
  }
  if (mark === 'wrong') {
    return (
      <>
        <path d={LEAF} {...line} opacity={0.62} />
        <path d="M-6.8 -3.2L6.8 -12.8" {...line} strokeWidth={1.7} />
      </>
    );
  }
  return (
    <>
      <circle cx={0} cy={-5.2} r={3.9} {...line} strokeWidth={1.4} />
      <path d="M0 -9.2C0 -10.9 .6 -12 1.7 -12.9" {...line} />
    </>
  );
}

export function ClaimMarkIcon({ mark, title }: { mark: Standing; title?: boolean }) {
  return (
    <svg className="tp-mark" data-mark={mark} viewBox="-7 -13.7 14 14" role="img" aria-label={STANDING_WORDS[mark]}>
      {title && <title>{STANDING_WORDS[mark]}</title>}
      {shape(mark)}
    </svg>
  );
}
