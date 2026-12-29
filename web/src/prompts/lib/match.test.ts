import { expect, test } from 'vitest';
import { hasAll, hitsIn, leadIn, termsOf } from './match';

const cut = (text: string, q: string) => hitsIn(text, termsOf(q)).map(([from, to]) => text.slice(from, to));

test('英文从词头对起、不分大小写；中文哪儿对上都算', () => {
  expect(cut('An Arrow flies narrowly past the arrowhead', 'arrow')).toEqual(['Arrow', 'arrow']);
  expect(cut('雨夜，便利店外的雨夜倒影', '雨夜')).toEqual(['雨夜', '雨夜']);
  expect(cut('f/2.8, 85mm lens', '85')).toEqual(['85']);
});

test('几个词都要有才算找到；重叠的只标一处', () => {
  expect(hasAll('雨夜，暖黄的灯', termsOf('灯 雨夜'))).toBe(true);
  expect(hasAll('雨夜，暖黄的灯', termsOf('灯 雪'))).toBe(false);
  expect(hasAll('narrowly', termsOf('arrow'))).toBe(false);
  expect(cut('film grain', 'film fil')).toEqual(['film']);
});

test('汉字挨着英文、数字的，原文空不空格都找得到，连着标黄（防：题目写「用 Excel」，搜「用Excel」没有）', () => {
  expect(cut('用 Excel 排班，再用Excel画图', '用excel')).toEqual(['用 Excel', '用Excel']);
  expect(cut('第 3 张（1.5x）', '第3张')).toEqual(['第 3 张']);
  expect(cut('镜头 1.5 倍，镜头 125 倍', '镜头1.5倍')).toEqual(['镜头 1.5 倍']);
  expect(cut('会用 excel 的人', '用  excel')).toEqual(['用', 'excel']);
  expect(hasAll('排班用 Excel', termsOf('excel排班'))).toBe(false);
});

test('换大小写不挪位置（防：前面有特别的字母，标黄标歪了）', () => {
  expect(cut('İstanbul at DAWN', 'dawn')).toEqual(['DAWN']);
});

test('露出搜到的那一处：从整词开始，不跨过上一行', () => {
  const text = 'first line\nThe quick brown fox jumps over the lazy dog near the old lighthouse';
  const at = text.indexOf('lighthouse'), from = leadIn(text, at);
  expect(text.slice(from, at)).toBe('over the lazy dog near the old ');
  expect(leadIn(text, text.indexOf('quick'))).toBe(text.indexOf('The'));
  expect(leadIn('短短一句', 2)).toBe(0);
});

test('中文从一小句的开头写起（防：开头是半个收尾的引号、时间码剩下的尾巴）', () => {
  const lead = (text: string, word: string, back: number) => text.slice(leadIn(text, text.indexOf(word), back), text.indexOf(word));
  expect(lead('「立春」。冰面裂开第一道缝，底下的水在动', '水', 14)).toBe('冰面裂开第一道缝，底下的');
  expect(lead('15–21s：起风了，船身歪了一下', '歪', 10)).toBe('起风了，船身');
  expect(lead('一个镜头拍完机位很低慢慢往前推', '推', 5)).toBe('低慢慢往前');
});
