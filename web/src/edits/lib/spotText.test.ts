// 刚改过的一处旁边那张小卡写什么（助手第 08 张）。
import { expect, test } from 'vitest';
import type { EditKnown, EditRow } from '../../bridge';
import { cardText, cardTitle } from './spotText';

const quote = { item: null, text: '编的原话' };
const known = (over: Partial<EditKnown> = {}): EditKnown => ({ topic: 'n1', name: '手冲咖啡', claim: 's1', said: null, section: null, passage: null, ...over });
const row = (kind: EditRow['kind'], over: Partial<EditRow> = {}) =>
  ({ id: 1, kind, state: 'done', was: null, text: null, why: null, quote: null, known: known(), ...over }) as EditRow;

test('题目写凭什么改的：说了为什么的写它，没说的看有没有原话（防：照他一句话改的，写成「已按原文」）', () => {
  expect(cardTitle(row('worded', { why: '原文说的是第二遍。', quote }))).toBe('原文说的是第二遍');
  expect(cardTitle(row('worded', { quote }))).toBe('已按原文修改');
  expect(cardTitle(row('worded'))).toBe('已按你的说法修改');
  expect(cardTitle(row('worded', { state: 'undone', why: '原文说的是第二遍' }))).toBe('已撤销，恢复为原来的写法');
  expect(cardTitle(row('marked', { state: 'undone' }))).toBe('已撤销');
  expect(cardTitle(row('worded', { state: 'asked' })), '每日检查列的，还没改（防：没点就写「已按原文修改」）').toBe('和原文不一致');
  expect(cardTitle(row('removed', { state: 'declined' }))).toBe('原文没有提到');
});

test('不是改字的几种：写着动了什么、原来是什么样（防：拿掉一句，小卡写成「新建的主题」）', () => {
  const page = known({ claim: null }), said = [
    row('marked', { was: 'single', text: 'disputed' }), row('renamed', { was: '手冲', known: page }), row('noted', { was: '先看水温。', known: page }),
    row('noted', { known: page }), row('moved', { was: '烧水' }), row('moved', { was: '做饭', known: page }), row('merged', { known: page }),
    row('removed', { known: known({ claim: null, said: '水温 92 度' }) }), row('made', { known: page }),
  ].map((one) => `${cardTitle(one)}｜${cardText(one)}`);
  expect(said).toEqual([
    '已更换标记｜标记由「单一来源」改为「有争议」', '已改名｜原名「手冲」', '已修改简介｜原来的简介：先看水温。', '已修改简介｜原来没有简介',
    '已移到这个主题｜原来在「烧水」', '已移动｜原来在「做饭」', '已并入这个主题｜并入的是「手冲咖啡」', '已拿掉一句｜水温 92 度', '新建的主题｜',
  ]);
});
