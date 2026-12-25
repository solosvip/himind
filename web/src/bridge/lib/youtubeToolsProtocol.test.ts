import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { createShell } from './shell';
import { BILI_TOOLS_DOWNLOADING, BILI_TOOLS_NEED, BILI_TRANSCRIBE_NEED } from './youtubeToolsProtocol';
import { parseYouTubeTools, waitsForTools, YOUTUBE_TOOLS_NEED_STATUS } from './youtubeToolsProtocol';

// YouTube 工具（YouTube这条线第 08 张）：照 app/Tests/Samples/WindowMessages.json 核对读得懂、发出去的一样
// （后台那边是 ShellTests/YouTubeToolsSamplesTests、AgentTests/YouTubeTranscribeTests）

function shellWithWire() {
  const sent: { id: number }[] = [];
  let receive: (raw: unknown) => void = () => {};
  const shell = createShell({ post: (message) => sent.push(message as { id: number }), listen: (handler) => void (receive = handler) });
  return { shell, sent, answer: (status: number, body: unknown) => receive({ type: 'response', id: sent.at(-1)!.id, status, body }) };
}

describe('YouTube 工具（YouTube这条线第 08 张）', () => {
  test('状态读得懂：下好的带两样的版本和上回看新版的时间，在下的带几成，换新版没成的带原因；写错了读不懂', () => {
    expect(parseYouTubeTools(samples.youtubeTools)).toEqual({
      state: 'ready',
      progress: 0,
      error: null,
      ytdlp: '2026.12.12',
      deno: '2.9.9',
      checkedAt: '2026-12-18T02:30:00Z',
    });
    expect(parseYouTubeTools(samples.youtubeToolsDownloading)).toMatchObject({ state: 'downloading', progress: 0.42, ytdlp: null });
    expect(parseYouTubeTools(samples.youtubeToolsKept)).toMatchObject({ state: 'ready', error: expect.stringContaining('校验') as unknown });
    expect(parseYouTubeTools({ ...samples.youtubeTools, state: 'gone' })).toBeNull();
    expect(parseYouTubeTools({ ...samples.youtubeTools, progress: '0' })).toBeNull();
    expect(parseYouTubeTools(null)).toBeNull();
  });

  test('网页发的问状态、点「检查更新」、答应了先下工具再点「转写」和样例一样', async () => {
    const { shell, sent, answer } = shellWithWire();
    const ask = async <T,>(asking: Promise<T>, sample: unknown, status: number, body: unknown) => {
      expect({ ...sent.at(-1)!, id: (sample as { id: number }).id }).toEqual(sample);
      answer(status, body);
      return asking;
    };
    const web = samples.webToShell;
    expect(await ask(shell.transcribe.tools(), web.youtubeToolsStatus, 200, samples.youtubeTools)).toMatchObject({ ok: true, value: { state: 'ready' } });
    const update = shell.transcribe.toolsAct('update');
    expect(await ask(update, web.youtubeToolsUpdate, 200, samples.youtubeToolsDownloading)).toMatchObject({ ok: true, value: { state: 'downloading' } });
    const start = shell.transcribe.start(7, 'fakeVid0001', true);
    expect(await ask(start, web.startTranscribeTools, 200, samples.transcripts[0])).toMatchObject({ ok: true, value: { state: 'queued' } });
    // 没答应的不带 tools（防：每次点「转写」都当答应了，不问就下）
    void shell.transcribe.start(7, '2.mp4', false);
    expect(sent.at(-1)).toMatchObject({ body: JSON.stringify({ id: 7, file: '2.mp4' }) });
  });

  test('点「转写」后台回 412 是 tools（详情问一句要不要先下）；别的接口回 412 照原话', async () => {
    const { shell, answer } = shellWithWire();
    const need = shell.transcribe.start(7, 'fakeVid0001');
    answer(YOUTUBE_TOOLS_NEED_STATUS, { status: 'rejected', error: '转写 YouTube 视频要先下载 YouTube 工具（约 80 MB），只下这一次，以后 himind 自己更新' });
    expect(await need).toMatchObject({ ok: false, reason: 'tools' });
    // 下载、补下载、导出的里面有哔哩哔哩的视频时也是（哔哩哔哩这条线第 06 张）；那句话和后台说的一字不差，网页照它认是哪种视频要用
    expect(BILI_TOOLS_NEED).toBe(samples.biliToolsNeed);
    for (const ask of [() => shell.mediaFiles.download({ ids: [7] }), () => shell.backfill.start({ images: [], videos: ['bili'] })]) {
      const asking = ask();
      answer(YOUTUBE_TOOLS_NEED_STATUS, { status: 'rejected', error: BILI_TOOLS_NEED });
      expect(await asking).toEqual({ ok: false, reason: 'tools', message: BILI_TOOLS_NEED });
    }
    const tidy = shell.transcribe.tidy(7, '2.mp4');
    answer(YOUTUBE_TOOLS_NEED_STATUS, { status: 'rejected', error: '不对' });
    expect(await tidy).toEqual({ ok: false, reason: 'failed', message: '不对' });
  });

  test('几条一起转里有没下到本机的哔哩哔哩视频（哔哩哔哩这条线第 08 张）：也先问，答应了带 tools 再来一回；要认的两句话和后台说的一字不差', async () => {
    const { shell, sent, answer } = shellWithWire();
    const many = shell.transcribe.startMany([7]);
    expect(sent.at(-1)).toMatchObject({ body: JSON.stringify({ ids: [7] }) });
    answer(YOUTUBE_TOOLS_NEED_STATUS, { status: 'rejected', error: BILI_TRANSCRIBE_NEED });
    expect(await many).toEqual({ ok: false, reason: 'tools', message: BILI_TRANSCRIBE_NEED });
    void shell.transcribe.startMany([7], true);
    expect({ ...sent.at(-1)!, id: 991 }).toEqual(samples.webToShell.startManyTranscribeTools);
    expect([BILI_TRANSCRIBE_NEED, BILI_TOOLS_DOWNLOADING]).toEqual([samples.biliTranscribeNeed, samples.biliToolsDownloading]);
    expect(['下载 YouTube 工具', samples.biliToolsDownloading, '建立索引'].map(waitsForTools)).toEqual([true, true, false]);
  });
});
