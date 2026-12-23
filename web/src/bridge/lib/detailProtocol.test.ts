// 详情的格式（第 1 段第 10 张工单）：后台照样例写的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseDetail, parseVideo } from './detailProtocol';
import { parseIncoming } from './protocol';
import { createShell, type Transport } from './shell';

const sample = samples.detail as unknown as Record<string, unknown>;
const clone = () => JSON.parse(JSON.stringify(sample)) as Record<string, any>;

describe('后台回的详情网页读得懂', () => {
  test('第一条、引用、推文串、评论和回复都在，字段换成网页的写法', () => {
    const detail = parseDetail(sample)!;
    expect(detail.id).toBe(7);
    expect(detail.savedAt).toEqual(new Date('2026-11-10T01:00:00Z'));
    expect(detail.file).toBe('/Users/me/himind资料库/收藏/X/@amu_tools/2026-10-22 一个好用的小工具/内容.md');
    expect(detail.root.authorName).toBe('工具箱阿木');
    expect(detail.root.text).toBe('第一行\n第二行 https://example.com');
    expect(detail.root.stats).toEqual({ replies: 128, reposts: 860, likes: 5400, views: 410000 });
    expect(detail.root.quote?.text).toBe('被引用的那条');
    // 媒体下载第 01 张：不下载的给原网站的地址，原网站拿不到的没有地址（防：两种新状态读不懂，整条详情打不开）
    expect(detail.root.quote?.media).toEqual([
      { kind: 'image', width: 1600, height: 900, src: 'https://pbs.twimg.com/media/fake-5.jpg?name=orig', state: 'remote', error: null, link: null, video: null, file: null },
      { kind: 'clip', width: 480, height: 480, src: null, state: 'gone', error: '原网站上已没有此文件（404），原内容可能已被删除', link: null, video: null, file: null },
    ]);
    // 防：没给的头像、发布时间读成 undefined，画成「undefined」或者 NaN 年
    expect(detail.root.quote?.avatar).toBeNull();
    expect(detail.root.quote?.publishedAt).toBeNull();
    expect(detail.root.quote?.quote).toBeNull();
    expect(detail.thread.map((post) => post.text)).toEqual(['推文串第二条']);
    expect(detail.comments.map((one) => [one.post.text, one.byAuthor])).toEqual([
      ['作者补充', true],
      ['别人的评论', false],
    ]);
    expect(detail.comments[1]!.replies.map((one) => one.post.text)).toEqual(['作者回他']);
  });

  test('图片：下好的有地址；没下好、没下成的没有地址，没下成写原因；视频带去 X 上看的地址', () => {
    expect(parseDetail(sample)!.root.media).toEqual([
      { kind: 'image', width: 1200, height: 800, src: 'himind://files/item/7/1.webp?v=2026-11-10T010000000Z', state: 'done', error: null, link: null, video: null, file: '1.webp' },
      { kind: 'clip', width: 720, height: 720, src: null, state: 'failed', error: '无法连接网络', link: null, video: null, file: '2.mp4' },
      { kind: 'video', width: 0, height: 0, src: null, state: 'pending', error: null, link: 'https://x.com/amu_tools/status/1/video/1', video: null, file: null },
    ]);
  });

  test('长文一段段读出来', () => {
    expect(parseDetail(sample)!.thread[0]!.article).toEqual({
      title: '长文标题',
      cover: null,
      blocks: [
        { kind: 'heading', text: '小标题', level: 1 },
        { kind: 'paragraph', text: '一段话' },
        { kind: 'media', medium: { kind: 'image', width: 800, height: 600, src: null, state: 'pending', error: null, link: null, video: null, file: null } },
        { kind: 'tweet', url: 'https://x.com/i/status/9' },
        { kind: 'divider' },
      ],
    });
  });

  test('哪里写得不对整条算读不懂，不半截显示', () => {
    const broken = [
      (d: Record<string, any>) => (d.root.media[0].kind = 'audio'),
      (d: Record<string, any>) => (d.root.media[0].state = 'half'),
      (d: Record<string, any>) => (d.root.quote = [d.root.quote[0], d.root.quote[0]]),
      (d: Record<string, any>) => (d.comments[0].by_author = 'yes'),
      (d: Record<string, any>) => (d.thread[0].article.blocks[0].level = 0),
      (d: Record<string, any>) => (d.thread[0].article.blocks.push({ kind: 'table' })),
      (d: Record<string, any>) => (d.root.published_at = '不是时间'),
      (d: Record<string, any>) => delete d.root.text,
      (d: Record<string, any>) => (d.thread = null),
    ];
    for (const breakIt of broken) {
      const d = clone();
      breakIt(d);
      expect(parseDetail(d)).toBeNull();
    }
  });
});

describe('网页要详情', () => {
  test('发的请求和样例一样；回 404 是这一条没有了（gone）', async () => {
    const sent: unknown[] = [];
    let receive: (raw: unknown) => void = () => {};
    const transport: Transport = { post: (message) => sent.push(message), listen: (handler) => (receive = handler) };
    const shell = createShell(transport);
    const asking = shell.detail(7);
    const request = sent.at(-1) as { id: number };
    expect({ ...request, id: 8 }).toEqual(samples.webToShell.requestDetail);
    receive({ type: 'response', id: request.id, status: 404, body: { error: '此收藏没有详情' } });
    expect(await asking).toEqual({ ok: false, reason: 'gone', message: '此收藏没有详情' });
    const again = shell.detail(7);
    receive({ type: 'response', id: (sent.at(-1) as { id: number }).id, status: 200, body: sample });
    const result = await again;
    expect(result.ok && result.value.root.text).toBe('第一行\n第二行 https://example.com');
    expect(parseIncoming({ type: 'response', id: 1, status: 200, body: sample })).not.toBeNull();
  });

  test('用浏览器打开：发的和样例一样；不是网上的地址不发', () => {
    const sent: unknown[] = [];
    const shell = createShell({ post: (message) => sent.push(message), listen: () => {} });
    shell.openLink('https://x.com/amu_tools/status/1');
    expect(sent.at(-1)).toEqual(samples.webToShell.open);
    const before = sent.length;
    // 防：推文里写着的 javascript:、本机文件地址被点出去
    for (const bad of ['javascript:alert(1)', 'file:///etc/passwd', 'himind://files/item/1/1.webp', 'https://', 'x.com/a']) shell.openLink(bad);
    expect(sent.length).toBe(before);
  });
});

describe('视频（媒体下载第 03 张）', () => {
  const [saved, online] = samples.videos as unknown as Record<string, unknown>[];
  const root = (media: unknown[]) => ({ ...clone(), root: { ...clone().root, media } });

  test('详情里的视频读得懂：外面是封面，video 是视频本身（存好的本机地址、没下的原网站那档）、现在几 p、各档和估的大小', () => {
    const [done, remote] = parseDetail(root([saved, online]))!.root.media;
    expect(done!.src).toBe('himind://files/item/7/1.webp?v=2026-11-10T010000000Z');
    expect(done!.video).toEqual({
      file: '2.mp4',
      src: 'himind://files/item/7/2.mp4?v=2026-11-10T010000000Z',
      state: 'done',
      error: null,
      lines: 720,
      qualities: [
        { lines: 360, width: 640, height: 360, bytes: 1040000, src: 'https://video.twimg.com/ext_tw_video/1/pu/vid/avc1/640x360/a.mp4' },
        { lines: 720, width: 1280, height: 720, bytes: 2720000, src: 'https://video.twimg.com/ext_tw_video/1/pu/vid/avc1/1280x720/a.mp4' },
        // 防：估不出大小的读成 undefined，菜单里写「约 NaN MB」
        { lines: 1080, width: 1920, height: 1080, bytes: null, src: null },
      ],
      transcript: null,
      number: null,
    });
    expect(remote!.video?.state).toBe('remote');
    // 视频转文字第 01 张：转好了的带着分段；这一条里第几个视频
    expect(remote!.video).toMatchObject({ number: 2, transcript: { state: 'done', segments: [{ start: 0 }, { start: 4.5 }] } });
    expect(remote!.video?.src).toBe('https://video.twimg.com/ext_tw_video/1/pu/vid/avc1/1280x720/a.mp4');
  });

  test('另下一档回的读得懂；写错的视频整条详情读不懂（不半截显示）', () => {
    expect(parseVideo(samples.videoDownload)).toMatchObject({ lines: 1080, state: 'pending' });
    const video = (saved as { video: Record<string, unknown> }).video;
    for (const bad of [{ file: 2 }, { lines: -1 }, { state: 'later' }, { qualities: [{ lines: 720, width: 1, height: 1, bytes: 'a' }] }, { qualities: [{ lines: 720, width: 1, height: 1, src: 3 }] }, { qualities: null }, { number: 0 }, { number: '2' }]) {
      expect(parseDetail(root([{ ...saved, video: { ...video, ...bad } }]))).toBeNull();
    }
  });

  test('网页发的另下一档和样例一样，回的是这个视频现在的样子', async () => {
    const sent: unknown[] = [];
    let receive: (raw: unknown) => void = () => {};
    const shell = createShell({ post: (message) => sent.push(message), listen: (handler) => void (receive = handler) });
    const asking = shell.downloadVideo(7, '2.mp4', 1080);
    const request = sent.at(-1) as { id: number };
    expect({ ...request, id: 81 }).toEqual(samples.webToShell.downloadVideo);
    receive({ type: 'response', id: request.id, status: 200, body: samples.videoDownload });
    expect(await asking).toMatchObject({ ok: true, value: { file: '2.mp4', lines: 1080, state: 'pending' } });
  });
});
