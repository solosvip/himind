import { expect, test } from 'vitest';
import { findsIn } from './filmFinds';

const text = '港口清晨，一只纸船。\n0–3s：猫蹲在栏杆上。\n3–6s：纸船漂过去。\n不要字幕。';
const span = (words: string) => ({ at: text.indexOf(words), length: words.length });
const spans = [span('0–3s：猫蹲在栏杆上。'), span('3–6s：纸船漂过去。')];
const found = (...terms: string[]) => {
  const { inside, note } = findsIn(text, spans, terms);
  return [inside.map((one) => (one ? text.slice(...one) : null)), note ? text.slice(...note) : null];
};

test('写在哪一段里的，只算那一段；段里段外都有的，看段里的就够了（防：整条都抬起来，看不出是哪几秒）', () => {
  expect(found('猫')).toEqual([['猫', null], null]);
  expect(found('纸船')).toEqual([[null, '纸船'], null]);
});

test('只写在开头、最后几行的：单独说，写在名字后面', () => {
  expect(found('字幕')).toEqual([[null, null], '字幕']);
  expect(found('猫', '清晨')).toEqual([['猫', null], '清晨']);
  expect(findsIn(text, spans, ['清晨']).note).toEqual([2, 4]);
});
