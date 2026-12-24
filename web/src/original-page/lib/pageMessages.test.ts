import { describe, expect, it } from 'vitest';
import {
  FRAME_MESSAGE,
  frameHeight,
  frameImage,
  frameKey,
  frameLost,
  frameMarked,
  frameOpen,
  frameScreen,
  frameVideo,
  frameVideos,
  frameWidth,
  parseFrameBackup,
  parseFrameKeys,
  parseFrameMarks,
} from './frameProtocol';
import { PAGE_MESSAGE, pageBackup, pageKeys, pageMarks, parsePageMessage } from './pageMessages';

describe('框和外面的网页说的话', () => {
  it('框里那一段说的，外面读得懂（防：两边各写各的，对不上就收不到高度、点小部件没反应）', () => {
    expect(FRAME_MESSAGE).toBe(PAGE_MESSAGE);
    const column = { left: 61.5, width: 557 };
    const background = 'rgb(255, 255, 255)';
    expect(parsePageMessage(frameHeight(1234.2, column, background))).toEqual({ kind: 'height', height: 1235, column, background });
    expect(parsePageMessage(frameOpen())).toEqual({ kind: 'open' });
    const images = [{ src: 'himind://page/3/a', width: 800, height: 600 }, { src: 'himind://page/3/b', width: 0, height: 0 }];
    const box = { left: 20, top: -300, width: 640, height: 480 };
    expect(parsePageMessage(frameImage(images, 1, box))).toEqual({ kind: 'image', images, index: 1, box });
  });

  it('普通网页：请外面把框排成多高、要多宽都读得懂；读不懂的不理（网页这条线第 03 张；防：漏网的东西把框撑到几十万高）', () => {
    expect(parsePageMessage(frameScreen(900))).toEqual({ kind: 'screen', height: 900 });
    expect(parsePageMessage(frameWidth(1100))).toEqual({ kind: 'width', width: 1100 });
    expect(parsePageMessage(frameWidth(0))).toEqual({ kind: 'width', width: 0 });
    expect(parsePageMessage(frameHeight(900, null, null))).toEqual({ kind: 'height', height: 900, column: null, background: null });
    for (const wrong of [frameScreen(0), frameScreen(1e6), frameScreen(Number.NaN), frameWidth(-1), frameWidth(1e6), { ...frameWidth(1), width: '1' }]) {
      expect(parsePageMessage(wrong)).toBeNull();
    }
  });

  it('正文那一栏写错了只当不知道，高度照收（防：原版里漏网的东西把下面那块信息挪出框外，或者一句写错连高度也丢了）', () => {
    const say = (column: unknown) => parsePageMessage({ type: PAGE_MESSAGE, kind: 'height', height: 900, column });
    for (const column of [undefined, null, 'x', { left: 'a', width: 557 }, { left: 0, width: -1 }, { left: Number.NaN, width: 557 }, { left: 0 }]) {
      expect(say(column)).toEqual({ kind: 'height', height: 900, column: null, background: null });
    }
    expect(say({ left: -3, width: 557 })).toEqual({ kind: 'height', height: 900, column: { left: -3, width: 557 }, background: null });
  });

  it('点图那句写错了不理（防：原版里漏网的东西拿一堆假图、越界的第几张让看大图出错）', () => {
    const image = { src: 'himind://page/3/a', width: 800, height: 600 };
    const box = { left: 0, top: 0, width: 100, height: 100 };
    const say = (more: Record<string, unknown>) => ({ type: PAGE_MESSAGE, kind: 'image', images: [image], index: 0, box, ...more });
    for (const data of [
      say({ images: [] }),
      say({ images: 'x' }),
      say({ images: Array.from({ length: 1001 }, () => image) }),
      say({ index: 1 }),
      say({ index: -1 }),
      say({ index: 0.5 }),
      say({ images: [{ ...image, src: 3 }] }),
      say({ images: [{ ...image, src: 'x'.repeat(2049) }] }),
      say({ images: [{ ...image, width: -1 }] }),
      say({ images: [{ ...image, height: Number.NaN }] }),
      say({ box: null }),
      say({ box: { ...box, width: -5 } }),
      say({ box: { ...box, left: Number.POSITIVE_INFINITY } }),
    ]) {
      expect(parsePageMessage(data)).toBeNull();
    }
  });

  it('别的话一律不理（防：原版里漏网的东西冒充 himind 说话）', () => {
    for (const data of [
      null,
      'open',
      { kind: 'open' },
      { type: 'other', kind: 'open' },
      { type: PAGE_MESSAGE, kind: 'navigate', url: 'https://example.com' },
      { type: PAGE_MESSAGE, kind: 'height', height: '100' },
      { type: PAGE_MESSAGE, kind: 'height', height: -1 },
      { type: PAGE_MESSAGE, kind: 'height', height: Number.POSITIVE_INFINITY },
    ]) {
      expect(parsePageMessage(data)).toBeNull();
    }
  });
});

describe('按键（焦点在原版框里时）', () => {
  const press = { code: 'KeyJ', key: 'j', ctrlKey: false, altKey: false, shiftKey: false, metaKey: false, repeat: false };

  it('外面说哪几组键归窗口，框里读得懂；框里交出来的键，外面读得懂（防：两边写法对不上，框里按键窗口收不到）', () => {
    expect(parseFrameKeys(pageKeys(['KeyJ', 'cmd+KeyC']))).toEqual(['KeyJ', 'cmd+KeyC']);
    const event = { ...press, metaKey: true, code: 'KeyC', key: 'c', target: {}, isComposing: false };
    expect(parsePageMessage(frameKey(event))).toEqual({ kind: 'key', press: { ...press, metaKey: true, code: 'KeyC', key: 'c' } });
    expect(parsePageMessage(frameKey({ ...press, repeat: true }))).toEqual({ kind: 'key', press: { ...press, repeat: true } });
    const longest = 'ctrl+alt+shift+cmd+BracketRight';
    expect(parseFrameKeys(pageKeys([longest])), '防：最长的一组键超了，整张单子不理，框里的键全不灵').toEqual([longest]);
  });

  it('写错了的不理（防：原版里漏网的东西冒充按键，或塞一大串）', () => {
    const say = (more: Record<string, unknown>) => ({ type: PAGE_MESSAGE, kind: 'key', ...press, ...more });
    const wrong = [say({ code: 3 }), say({ key: null }), say({ metaKey: 'yes' }), say({ repeat: undefined }), say({ code: 'K'.repeat(33) })];
    for (const data of [...wrong, { kind: 'key', ...press }]) {
      expect(parsePageMessage(data)).toBeNull();
    }
    for (const data of [null, { type: FRAME_MESSAGE, kind: 'keys', combos: 'KeyJ' }, { type: FRAME_MESSAGE, kind: 'keys', combos: [3] },
      { type: 'other', kind: 'keys', combos: [] }, { type: FRAME_MESSAGE, kind: 'keys', combos: Array.from({ length: 201 }, () => 'KeyJ') }]) {
      expect(parseFrameKeys(data)).toBeNull();
    }
  });
});

describe('只在备份里的图（待定第 154 张）', () => {
  const box = { left: 20, top: 1300.5, width: 637, height: 849.3 };

  it('外面说哪几张，框里读得懂；框里说占位的在哪，外面读得懂（防：两边写法对不上，原版里那几张不占位、上面不盖「从备份恢复」）', () => {
    const links = { '十.jpg': 'https://mmbiz.qpic.cn/fake/body-10.jpg?wx_fmt=jpeg' };
    expect(parseFrameBackup(pageBackup(['3.webp', '十.jpg'], links))).toEqual({ names: ['3.webp', '十.jpg'], links });
    expect(parseFrameBackup(pageBackup([])), '防：取回来了说空的，框里当没听懂，那几张一直占位').toEqual({ names: [], links: {} });
    expect(parsePageMessage(frameLost([{ name: '3.webp', box }]))).toEqual({ kind: 'lost', lost: [{ name: '3.webp', box }] });
    expect(parsePageMessage(frameLost([])), '防：都取回来了说空的，外面当没听懂，替换图一直盖着').toEqual({ kind: 'lost', lost: [] });
  });

  it('写错了的不理（防：原版里漏网的东西冒充 himind 让图占位，或者让外面盖一堆替换图）', () => {
    const said = (more: Record<string, unknown>) => ({ type: PAGE_MESSAGE, kind: 'backup', names: ['a'], links: {}, ...more });
    for (const data of [said({ names: [3] }), said({ names: [''] }), said({ names: 'a' }), said({ names: Array.from({ length: 1001 }, () => 'a') }),
      said({ links: undefined }), said({ links: { a: 3 } }), said({ type: 'other' }), { type: PAGE_MESSAGE, kind: 'keys', combos: ['a'] }]) {
      expect(parseFrameBackup(data)).toBeNull();
    }
    const say = (lost: unknown) => ({ type: PAGE_MESSAGE, kind: 'lost', lost });
    for (const data of [say('x'), say([{ name: '', box }]), say([{ name: 3, box }]), say([{ name: 'a', box: null }]),
      say([{ name: 'a', box: { ...box, width: -1 } }]), say([null]), say(Array.from({ length: 1001 }, () => ({ name: 'a', box })))]) {
      expect(parsePageMessage(data)).toBeNull();
    }
  });
});

describe('原版里标黄（待定第 242 张）', () => {
  const color = 'rgba(255, 204, 0, .4)';

  it('外面说标哪几处，框里读得懂；框里说在哪，外面读得懂（防：两边写法对不上，原版里不标、不滚过去）', () => {
    expect(parseFrameMarks(pageMarks(1, ['水温', 'Grind'], false, color))).toEqual({ ask: 1, words: ['水温', 'Grind'], quoted: false, color });
    expect(parseFrameMarks(pageMarks(2, ['先磨细一格。'], true, color))).toEqual({ ask: 2, words: ['先磨细一格。'], quoted: true, color });
    expect(parseFrameMarks(pageMarks(3, [], false, color))).toEqual({ ask: 3, words: [], quoted: false, color });
    const box = { left: 32, top: 1758.9, width: 576, height: 24 };
    expect(parsePageMessage(frameMarked(2, box, 680))).toEqual({ kind: 'marked', ask: 2, box, width: 680 });
    expect(parsePageMessage(frameMarked(3, null, 680))).toEqual({ kind: 'marked', ask: 3, box: null, width: 680 });
  });

  it('写错了的不理（防：原版里漏网的东西冒充 himind：往样式里塞别的、塞一大串字、叫窗口滚到乱七八糟的地方）', () => {
    const ask = (more: Record<string, unknown>) => ({ ...pageMarks(1, ['水温'], false, color), ...more });
    for (const wrong of [
      ask({ words: '水温' }),
      ask({ words: [1] }),
      ask({ words: Array.from({ length: 1001 }, () => '水') }),
      ask({ words: ['水'.repeat(10_001)] }),
      ask({ quoted: 1 }),
      ask({ ask: '1' }),
      ask({ color: 'red; } body { display: none' }),
      ask({ color: '' }),
      ask({ type: 'other' }),
      pageKeys([]),
    ]) {
      expect(parseFrameMarks(wrong)).toBeNull();
    }
    const box = { left: 0, top: 0, width: 10, height: 10 };
    for (const wrong of [
      { box: undefined }, { box: 'x' }, { box: { left: 0, top: 0, width: 10 } }, { box: { ...box, left: Number.NaN } }, { ask: null }, { width: -1 },
    ]) {
      expect(parsePageMessage({ ...frameMarked(1, box, 680), ...wrong })).toBeNull();
    }
  });
});

describe('原版里的视频（公众号这条线第 20 张）', () => {
  const box = { left: 20, top: 1600, width: 640, height: 372 };

  it('框里说视频在哪、点了哪段，外面读得懂（防：两边写法对不上，点了视频还是去浏览器，或者播放器盖错地方）', () => {
    expect(parsePageMessage(frameVideos([{ video: 'wxv_4800000000000000001', box }]))).toEqual({
      kind: 'videos',
      videos: [{ video: 'wxv_4800000000000000001', box }],
    });
    expect(parsePageMessage(frameVideos([])), '一段都没有也说').toEqual({ kind: 'videos', videos: [] });
    expect(parsePageMessage(frameVideo('wxv_4800000000000000001'))).toEqual({ kind: 'video', video: 'wxv_4800000000000000001' });
  });

  it('写错了的、不像微信编号的不理（防：原版里漏网的东西冒充 himind，叫后台去取编造的地址）', () => {
    for (const video of ['', 'wxv_', 'wxv_12a', '../1', 'wxv_1/2', 3, null]) {
      expect(parsePageMessage({ type: PAGE_MESSAGE, kind: 'video', video })).toBeNull();
      expect(parsePageMessage({ type: PAGE_MESSAGE, kind: 'videos', videos: [{ video, box }] })).toBeNull();
    }
    expect(parsePageMessage({ type: PAGE_MESSAGE, kind: 'videos', videos: [{ video: 'wxv_1', box: { ...box, height: -1 } }] })).toBeNull();
    expect(parsePageMessage({ type: PAGE_MESSAGE, kind: 'videos', videos: 'x' })).toBeNull();
  });
});
