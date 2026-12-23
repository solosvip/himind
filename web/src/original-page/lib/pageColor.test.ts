// 铺满：哪些底色能当整个详情的底色（公众号这条线第 12 张小样定的）。
import { expect, test } from 'vitest';
import { pageColor } from './pageColor';

test('白的、浅的跟着它；带一点透明的当不透明的用（防：底下透出窗口的纸，原版那一栏和两边颜色不一样）', () => {
  expect(pageColor('rgb(255, 255, 255)')).toBe('rgb(255, 255, 255)');
  expect(pageColor('rgb(250, 244, 232)')).toBe('rgb(250, 244, 232)');
  expect(pageColor('rgb(243, 226, 192)')).toBe('rgb(243, 226, 192)');
  expect(pageColor('rgba(255, 255, 255, 0.95)')).toBe('rgb(255, 255, 255)');
});

test('深的、中间的不跟（防：原版上面那行字、下面那块信息和工具栏的深色字铺在深底上看不见）', () => {
  for (const color of ['rgb(0, 0, 0)', 'rgb(30, 34, 44)', 'rgb(128, 128, 128)', 'rgb(214, 190, 150)']) expect(pageColor(color)).toBeNull();
});

test('没有底色、别的写法、夹带东西的都不认（这个值要写进样式里）', () => {
  for (const bad of [null, undefined, 7, '', 'white', 'transparent', 'rgb(300, 0, 0)', 'url(https://example.com/a.png)', 'rgb(255, 255, 255); color: red']) {
    expect(pageColor(bad)).toBeNull();
  }
});
