import { describe, expect, it } from 'vitest';
import type { VideoPart } from '../../bridge';
import { layout, lengthText, rowTip, sideText, summary } from './episodeRows';

const part = (more: Partial<VideoPart> = {}): VideoPart => ({
  page: 1, title: '认识刨子', file: '1.mp4', seconds: 500, state: 'remote', error: null, progress: null, ...more,
});

describe('layout：露哪几行', () => {
  it('六集以内全列，不收（防：两三集也要点一下才看得全）', () => {
    expect(layout(6, 5, false)).toEqual({ folds: false, first: 0, count: 6 });
  });
  it('多的只露五行，正在看的在第二行（防：换到后面几集，那一行跑到露不出来的地方）', () => {
    expect(layout(24, 0, false)).toEqual({ folds: true, first: 0, count: 5 });
    expect(layout(24, 1, false).first).toBe(0);
    expect(layout(24, 9, false).first).toBe(8);
  });
  it('最后几集贴着底，不露空行（防：看最后一集时下面空三行）', () => {
    expect(layout(24, 23, false).first).toBe(19);
    expect(layout(24, 22, false).first).toBe(19);
  });
  it('展开了整列都露', () => {
    expect(layout(24, 9, true)).toEqual({ folds: true, first: 0, count: 24 });
  });
});

describe('字', () => {
  it('头上：下了几集、总长；一集都没下、有一集不知道多长的不写（防：写出「已下载 0 集」、算少了的总长）', () => {
    expect(summary([part({ state: 'done' }), part({ seconds: 11_020 })])).toBe('已下载 1 集 · 总长 3 小时 12 分');
    expect(summary([part(), part()])).toBe('总长 17 分');
    expect(summary([part({ state: 'done' }), part({ seconds: null })])).toBe('已下载 1 集');
    expect(summary([part({ seconds: null })])).toBe('');
  });
  it('多长：整小时不写 0 分，不到一分钟写秒', () => {
    expect([lengthText(7200), lengthText(2520), lengthText(3599), lengthText(40)]).toEqual(['2 小时', '42 分', '1 小时', '40 秒']);
  });
  it('一行右边：下到几成、下载失败、多长（防：在下的看不出到哪了）', () => {
    expect(sideText(part({ state: 'pending', progress: 34 }))).toBe('34%');
    expect(sideText(part({ state: 'pending' }))).toBe('等待下载');
    expect(sideText(part({ state: 'failed', error: '无法连接网络' }))).toBe('下载失败');
    expect(sideText(part())).toBe('8:20');
    expect(sideText(part({ seconds: null }))).toBe('');
  });
  it('悬停说明写点了会怎样，没下成的带上原因（防：只写「下载失败」，不知道为什么）', () => {
    expect(rowTip(part({ state: 'done' }))).toBe('播放这一集');
    expect(rowTip(part())).toBe('下载并播放这一集');
    expect(rowTip(part({ state: 'failed', error: '无法连接网络' }))).toBe('无法连接网络，点击重新下载');
    expect(rowTip(part({ state: 'failed' }))).toBe('点击重新下载');
  });
});
