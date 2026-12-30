import { beforeEach, expect, test } from 'vitest';
import { BLANK } from '../../search';
import { bar, clearBar, endPick, enterBar, leaveBar, openBar, pickedOne, putQuery, startPick, typeInBar } from './bar';

const inX = { ...BLANK, source: 'x' };
beforeEach(clearBar);

test('叫开它：放好这一页的条件，带着词的写在框里；每回都让光标进去', () => {
  const { turn } = bar.get();
  openBar({ ...inX, q: '录音' });
  expect(bar.get()).toMatchObject({ on: true, text: '录音', query: inX, turn: turn + 1 });
  openBar();
  expect(bar.get()).toMatchObject({ on: true, text: '录音', query: BLANK, turn: turn + 2 });
});

test('点到别处：打了一半的字和条件留着，点回来接着打；没打字的，条件也不留', () => {
  openBar(inX);
  typeInBar('录');
  leaveBar();
  enterBar();
  expect(bar.get()).toMatchObject({ on: true, text: '录', query: inX });
  typeInBar('  ');
  leaveBar();
  expect(bar.get()).toMatchObject({ on: false, query: BLANK });
});

test('打着字去挑条件：原来的字先收着，挑好了放回来；打着字直接挑的，那几个字变成了胶囊，不留', () => {
  openBar();
  typeInBar('录音');
  startPick('author');
  expect(bar.get()).toMatchObject({ picking: 'author', text: '' });
  typeInBar('阿');
  startPick('time');
  expect(bar.get()).toMatchObject({ picking: 'time', text: '' });
  pickedOne({ ...BLANK, time: '本周' });
  expect(bar.get()).toMatchObject({ picking: null, text: '录音', query: { ...BLANK, time: '本周' } });
  pickedOne(inX);
  expect(bar.get()).toMatchObject({ text: '', query: inX });
});

test('正挑着就点到别处、不挑了：原来打的字还在（防：找作者打的那几个字当成要搜的）', () => {
  openBar();
  typeInBar('录音');
  startPick('category');
  typeInBar('工');
  endPick();
  expect(bar.get()).toMatchObject({ picking: null, text: '录音' });
  startPick('category');
  typeInBar('工');
  leaveBar();
  expect(bar.get()).toMatchObject({ on: false, picking: null, text: '录音' });
});

test('搜过了、按 Esc：清干净，下回从头来', () => {
  openBar(inX);
  typeInBar('录音');
  putQuery({ ...inX, time: '本周' });
  clearBar();
  expect(bar.get()).toMatchObject({ on: false, text: '', query: BLANK, picking: null });
});
