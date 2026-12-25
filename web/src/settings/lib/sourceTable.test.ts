import { describe, expect, it } from 'vitest';
import { autoKeyOf, listedSources, sourceDesc } from './sourceTable';

const off = {
  wechatAutoSave: false, xhsAutoSave: false, douyinAutoSave: false, redditAutoSave: false, youtubeAutoSave: false, biliAutoSave: false,
  insAutoSave: false, inboxTweetAutoSave: false, mediaDownload: { enabled: false, images: ['ins'], videos: [] },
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

  it('Instagram 那一行说为什么要下载，照它现在的勾写（防：只写存些什么，几天后图没了才知道要下载）', () => {
    expect(sourceDesc('ins', off)).toBe('视频地址几天后失效，届时无法播放');
    // 打开就存开着：没勾全的两件都要说；都勾着的只说会存到哪些
    const all = { enabled: false, images: ['ins'], videos: ['ins'] };
    expect(sourceDesc('ins', { ...off, mediaDownload: all })).toBe('图片和视频的地址几天后失效，不下载则届时无法查看');
    expect(sourceDesc('ins', { ...off, insAutoSave: true, mediaDownload: all })).toBe('短视频里刷到的每一条都会保存，首页浏览过的不会');
    expect(sourceDesc('ins', { ...off, insAutoSave: true })).toBe('视频地址几天后失效，届时无法播放；短视频里刷到的每一条都会保存，首页浏览过的不会');
  });

  it('名单里没有、还不能存的来源不列（防：设置里多出一行，网页上却没有按钮）；接上的都列，Instagram 也在', () => {
    const one = (id: string) => ({ id, images: false, videos: false });
    const listed = (preview: boolean) => listedSources([one('x'), one('ins'), one('podcast'), one('web')], preview).map((source) => source.id);
    expect(listed(false)).toEqual(['x', 'ins', 'web']);
    expect(listed(true)).toEqual(['x', 'ins', 'web']);
  });
});
