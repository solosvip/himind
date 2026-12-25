import { describe, expect, it } from 'vitest';
import { autoKeyOf, listedSources, sourceDesc } from './sourceTable';

const off = {
  wechatAutoSave: false, xhsAutoSave: false, douyinAutoSave: false, redditAutoSave: false, youtubeAutoSave: false, biliAutoSave: false,
  inboxTweetAutoSave: false,
};

describe('收集页那张总表', () => {
  it('抖音打开就存开着时说清刷到的每一条都会存（防：开了不知道会存下一大堆），关着说存些什么', () => {
    expect(sourceDesc('douyin', off)).toBe('视频、图文、显示出来的评论');
    expect(sourceDesc('douyin', { ...off, douyinAutoSave: true })).toBe('推荐页里刷到的每一条都会保存');
    expect(sourceDesc('wechat', { ...off, wechatAutoSave: true })).toBe('文章的原版和正文');
    // 哔哩哔哩默认会自己连着放下一个：开着的要知道那些也会存
    expect(sourceDesc('bili', { ...off, biliAutoSave: true })).toBe('自动连播到的视频也会保存，列表中浏览过的不会');
  });

  it('X 和网页没有打开就存（防：把「收件箱里的推文」那个开关当成 X 的，画成打开推文就存）', () => {
    expect(autoKeyOf('x')).toBeNull();
    expect(autoKeyOf('web')).toBeNull();
    expect(autoKeyOf('wxnote')).toBeNull();
    expect(autoKeyOf('xhs')).toBe('xhsAutoSave');
  });

  it('还不能存的来源不列（防：Instagram 一整行都是空的）', () => {
    const one = (id: string) => ({ id, images: false, videos: false });
    expect(listedSources([one('x'), one('ins'), one('web')]).map((source) => source.id)).toEqual(['x', 'web']);
  });
});
