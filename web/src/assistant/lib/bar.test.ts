import { beforeEach, expect, test } from 'vitest';
import { BLANK } from '../../search';
import {
  askBar, bar, clearBar, endPick, enterBar, foldBar, foldOpen, leaveBar, openBar, openTalk, pickedOne, putQuery, saidBar, showTalk, startPick, typeInBar,
} from './bar';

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

test('⌘F 叫开的记着是来搜的，点到别处、⌘J 就不算了（防：写着标注时按 ⌘F，回车把标注发了出去；或者搜过一回，标注再也发不出去）', () => {
  openBar();
  expect(bar.get().seek).toBe(true);
  leaveBar();
  enterBar();
  expect(bar.get().seek).toBe(false);
  openBar();
  askBar(null);
  expect(bar.get().seek).toBe(false);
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

test('⌘J：放好选中的那段字，条件不带；没打字就走开的，那段字也不留', () => {
  const quote = { text: '漂出港口', passage: '纸船漂出港口，两天才回来' };
  openBar(inX);
  askBar(quote);
  expect(bar.get()).toMatchObject({ on: true, quote, query: BLANK });
  leaveBar();
  expect(bar.get()).toMatchObject({ on: false, quote: null });
  askBar(quote);
  typeInBar('什么意思');
  leaveBar();
  askBar(null);
  expect(bar.get(), '防：打了一半走开，回来那段字没了').toMatchObject({ on: true, quote, text: '什么意思' });
});

test('展开说过的话：点到别处还开着；话交出去框里空出来，接着能说；⌘F 是来搜的，收起来', () => {
  typeInBar('再细说说');
  openTalk();
  leaveBar();
  expect(bar.get()).toMatchObject({ on: false, talk: true, text: '再细说说' });
  openTalk();
  saidBar();
  expect(bar.get()).toMatchObject({ on: true, talk: true, text: '' });
  openBar(inX);
  expect(bar.get()).toMatchObject({ on: true, talk: false });
});

test('没展开时说一句：框收起来。答完自己展开的，光标不抢', () => {
  openBar();
  typeInBar('是哪条');
  saidBar();
  expect(bar.get()).toMatchObject({ on: false, talk: false, text: '' });
  showTalk();
  expect(bar.get()).toMatchObject({ on: false, talk: true });
});

test('收起：打了一半的字还在；没展开的不管（防：Esc 本来是关详情的，被它吃掉）', () => {
  expect(foldOpen()).toBe(false);
  openTalk();
  typeInBar('打了一半');
  expect(foldOpen()).toBe(true);
  expect(bar.get()).toMatchObject({ on: false, talk: false, text: '打了一半' });
  enterBar();
  foldBar();
  expect(bar.get()).toMatchObject({ on: false, text: '打了一半' });
});
