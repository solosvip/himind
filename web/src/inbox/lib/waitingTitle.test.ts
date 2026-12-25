import { describe, expect, it } from 'vitest';
import { fetchText } from './FetchNote';
import { waitingTitle } from './InboxPage';

// 收件箱一行的标题（公众号这条线第 09、17 张，小红书这条线、抖音这条线第 05 张，Reddit这条线第 06 张，YouTube这条线第 07 张，网页这条线第 05 张）：手机只发来链接，标题要打开才知道
describe('waitingTitle', () => {
  it('公众号写「公众号文章」', () => {
    expect(waitingTitle({ site: null, source: 'wechat', url: 'https://mp.weixin.qq.com/s/abc' })).toBe('公众号文章');
  });
  it('小红书写「小红书笔记」（防：写成来源名「小红书」）', () => {
    expect(waitingTitle({ site: null, source: 'xhs', url: 'https://www.xiaohongshu.com/explore/6a0000000000000000000001' })).toBe('小红书笔记');
  });
  it('Reddit 写「Reddit 帖子」，App 的短链接也是（防：写成来源名「Reddit」，看不出是帖子；Reddit这条线第 06 张）', () => {
    expect(waitingTitle({ site: null, source: 'reddit', url: 'https://www.reddit.com/r/MadeUpModels/comments/1fake01/' })).toBe('Reddit 帖子');
    expect(waitingTitle({ site: null, source: 'reddit', url: 'https://www.reddit.com/r/MadeUpModels/s/AbC12dEfG' })).toBe('Reddit 帖子');
  });

  it('YouTube 写「YouTube 视频」，Shorts 发来的也是（防：写成来源名「YouTube」，看不出是视频；YouTube这条线第 07 张）', () => {
    expect(waitingTitle({ site: null, source: 'youtube', url: 'https://www.youtube.com/watch?v=fakeVid0001' })).toBe('YouTube 视频');
  });

  it('GitHub 写「GitHub 项目 · 名字」（防：一次发来二十个，全写一样的，不看链接分不清哪个没收到；GitHub这条线第 05 张）', () => {
    expect(waitingTitle({ site: null, source: 'github', url: 'https://github.com/made-up-author/tiny-lamp' })).toBe('GitHub 项目 · tiny-lamp');
  });

  it('哔哩哔哩分得出视频、老网址的专栏、动态（防：只写来源名，看不出是什么；哔哩哔哩这条线第 10 张）', () => {
    const title = (path: string) => waitingTitle({ site: null, source: 'bili', url: `https://www.bilibili.com/${path}` });
    expect(['video/BV1Fake00001?p=2', 'read/cv30000003', 'opus/900000000000000002'].map(title)).toEqual(['哔哩哔哩视频', '哔哩哔哩专栏', '哔哩哔哩动态']);
  });

  it('Instagram 分得出帖子、短视频（防：只写来源名，看不出是什么；Instagram这条线第 08 张）', () => {
    const title = (path: string) => waitingTitle({ site: null, source: 'ins', url: `https://www.instagram.com/${path}/` });
    expect(['p/Dmadeup0001', 'reel/Dmadeup0002', 'share/reel/Made00Share'].map(title)).toEqual(['Instagram 帖子', 'Instagram 短视频', 'Instagram 短视频']);
  });

  it('抖音写「抖音视频」，图文作品写「抖音图文」（防：写成来源名「抖音」，看不出是哪种）', () => {
    expect(waitingTitle({ site: null, source: 'douyin', url: 'https://www.douyin.com/video/7300000000000000001' })).toBe('抖音视频');
    expect(waitingTitle({ site: null, source: 'douyin', url: 'https://v.douyin.com/AbC123/' })).toBe('抖音视频');
    expect(waitingTitle({ site: null, source: 'douyin', url: 'https://www.douyin.com/note/7300000000000000002' })).toBe('抖音图文');
  });
  it('推文写「@账号 的推文」；链接里没有账号的写「推文」（防：写成 @i 的推文）', () => {
    expect(waitingTitle({ site: null, source: 'x', url: 'https://x.com/tool_amu/status/123' })).toBe('@tool_amu 的推文');
    expect(waitingTitle({ site: null, source: 'x', url: 'https://x.com/i/status/123' })).toBe('推文');
  });

  it('网页写「网页 · 网站名」，没认出网站的只写「网页」（防：短链接写成短链接的域名、网站名空着时多一个点）', () => {
    expect(waitingTitle({ source: 'web', url: 'https://t.example.com/abc', site: 'blog.example.com' })).toBe('网页 · blog.example.com');
    expect(waitingTitle({ source: 'web', url: 'https://t.example.com/abc', site: null })).toBe('网页');
  });
});

// himind 自己去收的走到哪了（GitHub这条线第 05 张）
describe('fetchText', () => {
  const now = new Date(2026, 11, 24, 11, 0);
  it('排着、在收各写一句；停着写为什么、几点自动继续；没收成写为什么', () => {
    expect(fetchText({ state: 'queued', why: null, until: null }, now)).toBe('等待收取');
    expect(fetchText({ state: 'running', why: null, until: null }, now)).toBe('正在收取');
    const why = 'GitHub 限制了访问频率';
    expect(fetchText({ state: 'paused', why, until: new Date(2026, 11, 24, 11, 20) }, now)).toBe('GitHub 限制了访问频率，11:20 自动继续');
    expect(fetchText({ state: 'paused', why, until: new Date(2026, 11, 25, 0, 5) }, now)).toBe('GitHub 限制了访问频率，明天 0:05 自动继续');
    expect(fetchText({ state: 'failed', why: '项目不存在，或已设为私密', until: null }, now)).toBe('项目不存在，或已设为私密');
  });
});
