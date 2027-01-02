import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parsePictures, parsePicturesQueued, PICTURE_READ_PATH, pictureReadBody, PICTURES_PATH } from './pictureWords';

test('图片文字：读得懂后台写的各种样子，和样例一样', () => {
  const pictures = parsePictures(samples.pictureTexts)!;
  expect(pictures.map((one) => [one.file, one.n, one.state, one.text, one.problem])).toEqual([
    ['1.webp', 1, 'done', '水温 92 度\n粉水比 1:15', null],
    ['2.webp', 2, null, '', null],
    ['3.webp', 3, 'reading', '', null],
    ['4.webp', 4, 'failed', '', '图片无法读取'],
    ['5.webp', 5, 'done', '', null],
  ]);
  expect(pictures[3]!.src).toBeNull();
  expect(pictures[0]!.src).toBe('himind://files/item/7/original/1.webp');
  expect(parsePicturesQueued(samples.picturesQueued)).toBe(2);
});

test('问和叫认的，和样例里网页发的一样', () => {
  const { requestPictures, readPictures } = samples.webToShell;
  expect(`${PICTURES_PATH}?id=7`).toBe(requestPictures.path);
  expect(PICTURE_READ_PATH).toBe(readPictures.path);
  expect(JSON.stringify(pictureReadBody(7, ['2.webp']))).toBe(readPictures.body);
});

test('看不懂的样子不当成没认过', () => {
  expect(parsePictures({ id: 7, pictures: [{ file: '1.webp', n: 1, state: 'lost' }] })).toBeNull();
  expect(parsePictures({ id: 7 })).toBeNull();
});
