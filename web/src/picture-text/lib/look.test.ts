import { describe, expect, test } from 'vitest';
import type { ItemPicture } from '../../bridge';
import { copiedWords, picturesLook } from './look';

const one = (n: number, over: Partial<ItemPicture> = {}): ItemPicture => ({ file: `${n}.webp`, n, src: null, state: null, text: '', problem: null, ...over });
const done = (n: number, text: string) => one(n, { state: 'done', text });
const failed = (n: number, problem: string | null = '图片无法读取') => one(n, { state: 'failed', problem });

describe('「图片文字」那一行写什么', () => {
  test('一张都没认过：一颗「识别」，几张的写几张', () => {
    expect(picturesLook([one(1)]).cap).toEqual({ label: '识别', act: 'read' });
    expect(picturesLook([one(1), one(2)])).toMatchObject({ cap: { label: '识别 2 张图片', act: 'read' }, note: null, files: ['1.webp', '2.webp'] });
  });

  test('在认：写到第几张，点不动', () => {
    expect(picturesLook([one(1, { state: 'reading' })]).cap).toEqual({ label: '正在识别', act: 'busy' });
    expect(picturesLook([done(1, '水温'), one(2, { state: 'reading' }), one(3, { state: 'reading' })]).cap?.label).toBe('正在识别 2/3');
  });

  test('认好了：几张有字、一共多少字（空白不算）；没字的说没有', () => {
    expect(picturesLook([done(1, '水温 92\n度')]).cap).toEqual({ label: '5 字', act: 'open' });
    expect(picturesLook([done(1, '水温'), done(2, ''), done(3, '粉水比')]).cap?.label).toBe('2 张，5 字');
    expect(picturesLook([done(1, ' ')])).toMatchObject({ cap: null, note: '图片中没有文字' });
  });

  test('认过几张、还有没认的：另给「识别其余」，只认没认过的', () => {
    expect(picturesLook([done(1, '水温'), one(2)])).toMatchObject({ cap: { label: '1 张，2 字', act: 'open' }, rest: '识别其余 1 张', files: ['2.webp'] });
  });

  test('没认成：写为什么，能再来（防：点了没动静，不知道哪里不对）', () => {
    expect(picturesLook([failed(1)])).toMatchObject({ cap: { label: '重新识别', act: 'read' }, note: '未能识别：图片无法读取' });
    expect(picturesLook([failed(1), failed(2)])).toMatchObject({ cap: { label: '重新识别 2 张图片' }, note: '2 张未能识别：图片无法读取' });
    expect(picturesLook([done(1, '水温'), failed(2), one(3)])).toMatchObject({ rest: '识别其余 2 张', note: '1 张未能识别：图片无法读取' });
  });
});

test('合成一份拷走：不止一张时写明是图几，没字的不写', () => {
  expect(copiedWords([done(1, '水温\n')])).toBe('水温');
  expect(copiedWords([done(1, '水温'), done(2, ''), done(3, '粉水比')])).toBe('图 1\n水温\n\n图 3\n粉水比');
});
