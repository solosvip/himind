// 助手刚改过的一处画在哪、画成什么样（助手第 08 张）：只划变了的几个字，认不准的不画，画不出来的说一声让小卡去写。
import { describe, expect, test } from 'vitest';
import type { Claim, Paragraph, Topic } from '../../../bridge';
import { planTopic } from '../plan';
import type { Piece } from '../prose';
import { placeEdited, sameEnds, type Edited, type Placed } from './placeEdited';

const today = new Date('2026-12-31T04:00:00Z');
const claim = (id: string, facet: string, text: string, row?: { label: string; short: string }): Claim =>
  ({ id, facet, text, mark: 'single', unused: null, was: [], supports: [], ...(row && { row: true, ...row }) }) as unknown as Claim;
const paragraph = (id: string, facet: string, text: string): Paragraph => ({ id, facet, by: 'ai', text, stale: null }) as unknown as Paragraph;
const facets = [{ id: 'f1', name: '水温' }, { id: 'v1', name: '结论' }] as unknown as Topic['facets'];
const page = (claims: Claim[], paragraphs: Paragraph[]) => planTopic({ facets, claims, paragraphs });
const at = (over: Partial<Edited>) => ({ claim: null, passage: null, was: null, now: null, off: false, ...over });

/** 画出来的写成一行：[旧的>新的] 是改过的那几个字 */
const drawn = (pieces: readonly Piece[]) =>
  pieces.map((one) => (one.style === 'edit' ? `[${one.was ?? ''}>${one.text}]` : one.text)).join('').replaceAll('\u2060', '');
function lines({ plan }: Placed): string[] {
  return plan.sections.flatMap((one) => one.parts).flatMap((part) => part.blocks).flatMap((block) => {
    if (block.kind === 'choices') return block.rows.map((row) => drawn(row.pick));
    if (!('lead' in block)) return [];
    return [block.lead, ...block.lines].map((line) => line.map((run) => drawn([...run.body, ...run.tail])).join(''));
  }).filter(Boolean);
}

describe('两份字哪几个字变了', () => {
  test('头尾一样的不动，不从一个数、一个词中间切开', () => {
    expect(sameEnds('两分半到三分钟滴完', '三分钟以内滴完')).toEqual([0, 2]);
    expect(sameEnds('等 5 分钟再开盖', '等 8 分钟再开盖'), '「5 分钟」是一块，一起换').toEqual([2, 3]);
  });
  test('只在后面添了半句：标点前面能下刀（防：前半句一样也整句划掉）', () => {
    expect(sameEnds('先烧到 94 度', '先烧到 94 度，低了还是酸')).toEqual([8, 0]);
  });
});

describe('换正文里的几个字', () => {
  const now = '**先看时间。** 十五克豆子，三分钟以内滴完算正常[^s1]。再看颜色[^s2]。';
  const edit = at({ passage: 'p1', was: '两分半到三分钟滴完', now: '三分钟以内滴完' });
  const claims = [claim('s1', 'f1', '两分半到三分钟滴完'), claim('s2', 'f1', '看颜色')];

  test('画在那一句里，点中的是引着它的那一句', () => {
    const placed = placeEdited(page(claims, [paragraph('p1', 'f1', now)]), edit, today);
    expect(lines(placed).join('')).toContain('十五克豆子，[两分半到三分钟>三分钟以内]滴完算正常');
    expect([placed.drawn, placed.chosen?.claim, placed.part]).toEqual([true, 's1', 'p1']);
  });

  test('同样的几个字这一段里有两处：认不准，不画，小卡跟着这一段（防：划错地方）', () => {
    const twice = paragraph('p1', 'f1', '三分钟以内滴完[^s1]。慢的也要三分钟以内滴完[^s2]。'), placed = placeEdited(page(claims, [twice]), edit, today);
    expect([placed.drawn, placed.part, lines(placed).join().includes('[')]).toEqual([false, 'p1', false]);
  });

  test('撤了：页上是原来的字，不画，还点着那一句', () => {
    const back = paragraph('p1', 'f1', now.replace('三分钟以内滴完', '两分半到三分钟滴完'));
    const placed = placeEdited(page(claims, [back]), { ...edit, off: true }, today);
    expect([placed.drawn, placed.chosen?.claim, lines(placed).join().includes('[')]).toEqual([false, 's1', false]);
  });

  test('那一段后来没了：不画，也没有哪一段好跟着', () => {
    expect(placeEdited(page(claims, [paragraph('p2', 'f1', '别的[^s1]。')]), edit, today)).toMatchObject({ drawn: false, part: null });
  });
});

describe('换一句说法', () => {
  test('正文里没照原样写着它（只引到它）：不画，旧的新的由小卡写，点中的还是引着它的那一处', () => {
    const plan = page([claim('s1', 'f1', '中号 480 毫升')], [paragraph('p1', 'f1', '人多买大一号[^s1]。')]);
    const placed = placeEdited(plan, at({ claim: 's1', was: '中号一次最多出 480 毫升', now: '中号 480 毫升' }), today);
    expect(placed).toMatchObject({ drawn: false, chosen: { claim: 's1' }, part: null });
  });

  test('单列着的一句：在那一行里画；一样的不到三分之一，整句换', () => {
    const plan = page([claim('s1', 'f1', '深烘八十八度，再高就苦')], []);
    const placed = placeEdited(plan, at({ claim: 's1', was: '88 度就够，再高发苦', now: '深烘八十八度，再高就苦' }), today);
    expect([placed.drawn, drawn(placed.plan.redrawn!.pieces)]).toEqual([true, '[88 度就够，再高发苦>深烘八十八度，再高就苦]']);
  });

  test('只换了标记：没有字好画，点中那一句', () => {
    const plan = page([claim('s1', 'f1', '看颜色')], [paragraph('p1', 'f1', '看颜色[^s1]。')]);
    expect(placeEdited(plan, at({ claim: 's1' }), today)).toMatchObject({ drawn: false, chosen: { claim: 's1' } });
  });

  test('改的是这一页自己：哪一句都不点中，小卡写在题目下面', () => {
    const plan = page([claim('s1', 'f1', '看颜色')], [paragraph('p1', 'f1', '看颜色[^s1]。')]);
    expect(placeEdited(plan, at({}), today)).toEqual({ plan, drawn: false, chosen: null, part: null });
  });
});
