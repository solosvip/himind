import { expect, it } from 'vitest';
import { editingAt, firstSeen, keepTyped, startEditing, stopEditing } from './editing';

it('改着一处又去改另一处：两处都开着，先前打的字还在（防：没存的那段悄悄没了）', () => {
  startEditing({ kind: 'paragraph', id: 'p1', base: '原来的一段' });
  keepTyped(editingAt('paragraph', 'p1')!, '原来的一段，补了半句');
  startEditing({ kind: 'paragraph', id: 'p2', base: '另一段' });
  startEditing({ kind: 'add', id: 'p1' });
  expect(editingAt('paragraph', 'p1')).toMatchObject({ base: '原来的一段', draft: '原来的一段，补了半句' });
  stopEditing('paragraph', 'p2');
  expect([editingAt('paragraph', 'p1'), editingAt('add', 'p1'), editingAt('paragraph', 'p2')].map(Boolean)).toEqual([true, true, false]);
  stopEditing('paragraph', 'p1');
  stopEditing('add', 'p1');
});

it('开着的又点一次「改这句」：字和当初那一刻的原文都不换，光标放回去；换页回来重新画的不抢光标', () => {
  startEditing({ kind: 'claim', id: 's1', base: '闷蒸三十秒' });
  const first = editingAt('claim', 's1')!;
  expect([firstSeen(first), firstSeen(first)]).toEqual([true, false]);
  keepTyped(first, '闷蒸四十秒');
  startEditing({ kind: 'claim', id: 's1', base: '后台刚重写过的' });
  const again = editingAt('claim', 's1')!;
  expect(again).toMatchObject({ base: '闷蒸三十秒', draft: '闷蒸四十秒' });
  expect(firstSeen(again)).toBe(true);
  stopEditing('claim', 's1');
});
