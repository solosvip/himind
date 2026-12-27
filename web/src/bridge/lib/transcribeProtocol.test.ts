import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseDetail } from './detailProtocol';
import { createShell } from './shell';
import { parseTranscribeQueued, parseTranscribeSettings, parseTranscribeTested, parseTranscript, stamp, TRANSCRIBE_UNSET_STATUS } from './transcribeProtocol';

// 视频转文字（视频转文字第 01 张）：照 app/Tests/Samples/WindowMessages.json 核对读得懂、发出去的一样（后台那边是 AgentTests/TranscribeTests）

function shellWithWire() {
  const sent: { id: number }[] = [];
  let receive: (raw: unknown) => void = () => {};
  const shell = createShell({ post: (message) => sent.push(message as { id: number }), listen: (handler) => void (receive = handler) });
  return { shell, sent, answer: (status: number, body: unknown) => receive({ type: 'response', id: sent.at(-1)!.id, status, body }) };
}

describe('视频转文字（视频转文字第 01 张）', () => {
  test('转到哪了读得懂：排着、在转带几成、转好了带分段、没转成带原因', () => {
    const [queued, running, done, failed] = (samples.transcripts as unknown[]).map(parseTranscript);
    expect(queued).toEqual({ state: 'queued', progress: 0, error: null, segments: [], tidied: null, tidying: null, models: null, translation: null });
    expect(running).toMatchObject({ state: 'running', progress: 0.4 });
    expect(done!.segments).toEqual([
      { start: 0, end: 4.5, text: '大家好，今天聊聊怎么做笔记。' },
      { start: 4.5, end: 9.25, text: '先说为什么要记。' },
    ]);
    expect(failed).toMatchObject({ state: 'failed', error: '原视频已不可访问' });
  });

  test('翻过的外文（待定第 29 张）：读得懂是外文、译文、谁翻的；中文的没有 foreign；写错了整条读不懂', () => {
    const translated = parseTranscript(samples.translatedTranscript);
    expect(translated).toMatchObject({ foreign: true, translation: { segments: ['大家好，今天聊聊笔记。', ''], tidied: null }, models: { transcribed: 'whisper-1', tidied: null, translated: 'Gemini 轻量' } });
    expect(parseTranscript(samples.transcripts[2])).not.toHaveProperty('foreign');
    expect(parseTranscript({ ...samples.translatedTranscript, foreign: 'yes' })).toBeNull();
    expect(parseTranscript({ ...samples.translatedTranscript, translation: { segments: [1] } })).toBeNull();
    expect(parseTranscript({ ...samples.translatedTranscript, models: { translated: 2 } })).toBeNull();
    // 翻到一半的：先给看的样子、翻到几成；翻好的没有这两项；写错了整条读不懂
    expect(parseTranscript(samples.halfTranslatedTranscript)).toMatchObject({
      translation: null,
      draft: { segments: ['大家好，今天聊聊笔记。', 'First, why.', 'Then, how.'] },
      draftProgress: { done: 42, total: 60, pieces: 3, running: true },
    });
    expect(parseTranscript(samples.translatedTranscript)).not.toHaveProperty('draft');
    expect(parseTranscript({ ...samples.halfTranslatedTranscript, draft: { segments: [1] } })).toBeNull();
    // 开着「外文的转完翻成中文」、自己翻没成：读得懂原因（卡片写「重试翻译」）；不在翻的没有这一项；写错了整条读不懂
    expect(parseTranscript(samples.translateFailedTranscript)).toMatchObject({
      translation: null,
      translating: { state: 'failed', error: '尚未选择翻译模型，请在设置的「AI 功能」中选择' },
    });
    expect(parseTranscript(samples.translatedTranscript)).not.toHaveProperty('translating');
    expect(parseTranscript({ ...samples.translateFailedTranscript, translating: { state: 'done' } })).toBeNull();
  });

  test('转好的读得懂谁转的、整理好的读得懂谁整理的（待定第 29 张）；没记过是 null，写错了整条读不懂', () => {
    const transcripts = (samples.transcripts as unknown[]).map(parseTranscript);
    expect(transcripts[2]!.models).toEqual({ transcribed: 'Qwen3-ASR 1.7B（本机）', tidied: null, translated: null });
    expect(transcripts[4]!.models).toEqual({ transcribed: 'whisper-1', tidied: 'DeepSeek-V3', translated: null });
    expect(transcripts[0]!.models).toBeNull();
    expect(parseTranscript({ ...(samples.transcripts[2] as object), models: { transcribed: 3 } })).toBeNull();
    expect(parseTranscript({ ...(samples.transcripts[2] as object), models: '谁' })).toBeNull();
  });

  test('本机模型因为内存不够排着（本地模型统一管理第 03 张）：读得懂在等谁；不用等的没有这一项；写的不是字整条读不懂', () => {
    const transcripts = (samples.transcripts as unknown[]).map(parseTranscript);
    expect(transcripts[7]).toMatchObject({ state: 'running', waitingFor: '建立索引' });
    expect(transcripts[8]).toMatchObject({ state: 'running', waitingFor: '搜索' });
    expect(transcripts[0]).not.toHaveProperty('waitingFor');
    expect(parseTranscript({ ...(samples.transcripts[0] as object), waiting_for: 3 })).toBeNull();
  });

  test('本机模型先补装库（本地模型统一管理第 02 张）：读得懂在更新库；不是的没有这一项；写的不是 true 整条读不懂', () => {
    const transcripts = (samples.transcripts as unknown[]).map(parseTranscript);
    expect(transcripts.at(-1)).toMatchObject({ state: 'running', updating: true });
    expect(transcripts.slice(0, -1).every((one) => one !== null && !('updating' in one))).toBe(true);
    expect(parseTranscript({ ...(samples.transcripts[1] as object), updating: 'yes' })).toBeNull();
  });

  test('整理到哪了读得懂（第 05 张）：整理好了带整理稿、在整理、没整理成带原因；写错的整条读不懂', () => {
    const [, , , , tidied, tidying, untidied] = (samples.transcripts as unknown[]).map(parseTranscript);
    expect(tidied).toMatchObject({ state: 'done', tidied: '大家好，今天聊聊怎么做笔记。\n\n先说为什么要记。', tidying: null });
    expect(tidied!.segments).toHaveLength(2);
    expect(tidying).toMatchObject({ state: 'done', tidied: null, tidying: { state: 'running', error: null } });
    expect(untidied).toMatchObject({ tidying: { state: 'failed', error: '尚未为「校对」选择模型，请在设置的「AI 功能」中选择' } });
    const done = samples.transcripts[2] as Record<string, unknown>;
    for (const bad of [{ tidied: 3 }, { tidying: { state: 'done' } }, { tidying: { state: 'running', error: 1 } }, { tidying: 'running' }]) {
      expect(parseTranscript({ ...done, ...bad })).toBeNull();
    }
  });

  test('写错的读不懂；详情里视频的 transcript 写错，整条详情读不懂', () => {
    const done = samples.transcripts[2] as Record<string, unknown>;
    for (const bad of [{ state: 'later' }, { progress: 2 }, { progress: -1 }, { segments: [{ start: 'a', end: 1, text: '' }] }, { segments: null }, { error: 3 }]) {
      expect(parseTranscript({ ...done, ...bad })).toBeNull();
    }
    const [saved] = samples.videos as unknown as Record<string, unknown>[];
    const video = (saved as { video: Record<string, unknown> }).video;
    const detail = (transcript: unknown) => {
      const clone = JSON.parse(JSON.stringify(samples.detail)) as { root: Record<string, unknown> };
      return parseDetail({ ...clone, root: { ...clone.root, media: [{ ...saved, video: { ...video, transcript } }] } });
    };
    expect(detail(done)!.root.media[0]!.video!.transcript!.segments).toHaveLength(2);
    expect(detail({ ...done, state: 'later' })).toBeNull();
  });

  test('设置和试一下的回话读得懂：只说有没有密钥；没设好说差什么；不通的说哪一项不对', () => {
    expect(parseTranscribeSettings(samples.transcribeSettings)).toEqual({
      engine: 'online',
      url: 'https://api.openai.com/v1',
      model: 'whisper-1',
      hasKey: true,
      ready: true,
      missing: null,
      when: 'downloaded',
      tidy: true,
      translate: true,
    });
    expect(parseTranscribeSettings({ url: '', model: '', has_key: false, ready: false, when: 'manual', tidy: false, translate: false })).toMatchObject({ engine: null, missing: null, when: 'manual', tidy: false });
    // 第 03 张：选了本机模型、还没下好，后台说差什么（详情里视频下面照它写）；写成别的样子读不懂
    expect(parseTranscribeSettings(samples.transcribeSettingsLocal)).toMatchObject({ engine: 'local', ready: false, missing: '本地语音识别尚未下载，请在设置的「模型」中下载' });
    expect(parseTranscribeSettings({ ...samples.transcribeSettingsLocal, missing: 3 })).toBeNull();
    // 第 05 张：转完整理没写、写错都读不懂（后台一定会写）
    expect(parseTranscribeSettings({ ...samples.transcribeSettings, tidy: undefined })).toBeNull();
    // 待定第 29 张：外文的转完翻成中文没写、写错都读不懂（后台一定会写）
    expect(parseTranscribeSettings({ ...samples.transcribeSettings, translate: undefined })).toBeNull();
    expect(parseTranscribeSettings({ ...samples.transcribeSettings, translate: 'yes' })).toBeNull();
    expect(parseTranscribeSettings({ ...samples.transcribeSettings, tidy: 'yes' })).toBeNull();
    expect(parseTranscribeSettings({ ...samples.transcribeSettings, engine: 'cloud' })).toBeNull();
    // 第 04 张：什么时候转写错、没写都读不懂（后台一定会写）
    expect(parseTranscribeSettings({ ...samples.transcribeSettings, when: 'later' })).toBeNull();
    expect(parseTranscribeSettings({ ...samples.transcribeSettings, when: undefined })).toBeNull();
    expect(parseTranscribeQueued(samples.transcribeQueued)).toEqual({ queued: 2, skipped: 1, waitingFor: '建立索引' });
    expect(parseTranscribeQueued({ queued: 2, skipped: 1 })).toEqual({ queued: 2, skipped: 1 });
    expect(parseTranscribeQueued({ queued: 2, skipped: 1, waiting_for: 3 })).toBeNull();
    expect(parseTranscribeQueued({ queued: -1, skipped: 0 })).toBeNull();
    expect(parseTranscribeQueued({ queued: 1.5, skipped: 0 })).toBeNull();
    expect(parseTranscribeTested(samples.transcribeTested)).toEqual({ ok: true, seconds: 1.5, message: '', field: null });
    expect(parseTranscribeTested(samples.transcribeTestFailed)).toMatchObject({ ok: false, field: 'key' });
    expect(parseTranscribeTested({ ...samples.transcribeTestFailed, field: 'name' })).toBeNull();
  });

  test('网页发的读设置、存设置、试一下、点「转写」和样例一样', async () => {
    const { shell, sent, answer } = shellWithWire();
    const ask = async <T,>(asking: Promise<T>, sample: unknown, status: number, body: unknown) => {
      expect({ ...sent.at(-1)!, id: (sample as { id: number }).id }).toEqual(sample);
      answer(status, body);
      return asking;
    };
    const web = samples.webToShell;
    expect(await ask(shell.transcribe.settings(), web.requestTranscribeSettings, 200, samples.transcribeSettings)).toMatchObject({ ok: true, value: { ready: true } });
    const draft = { engine: 'online' as const, url: 'https://api.openai.com/v1', model: 'whisper-1', key: 'sk-test-0000' };
    expect(await ask(shell.transcribe.save(draft), web.saveTranscribeSettings, 200, samples.transcribeSettings)).toMatchObject({ ok: true });
    // 防：没填密钥也送个空的过去，把存着的密钥删了
    expect(await ask(shell.transcribe.test({ url: 'https://api.openai.com/v1', model: 'whisper-1' }), web.testTranscribe, 200, samples.transcribeTestFailed)).toMatchObject({
      ok: true,
      value: { ok: false, field: 'key' },
    });
    expect(await ask(shell.transcribe.start(7, '2.mp4'), web.startTranscribe, 200, samples.transcripts[0])).toMatchObject({ ok: true, value: { state: 'queued' } });
    // 第 04 张：设置里改「什么时候转」（只送这一项要的，不带密钥）、多选几条一起转
    const when = shell.transcribe.save({ engine: 'online', url: 'https://api.openai.com/v1', model: 'whisper-1', when: 'downloaded' });
    expect(await ask(when, web.saveTranscribeWhen, 200, samples.transcribeSettings)).toMatchObject({ ok: true, value: { when: 'downloaded' } });
    expect(await ask(shell.transcribe.startMany([7, 8]), web.startManyTranscribe, 200, samples.transcribeQueued)).toEqual({ ok: true, value: { queued: 2, skipped: 1, waitingFor: '建立索引' } });
    // 第 05 张：设置里开「自动校对」（只送这一项要的）、详情里点「校对」
    const tidy = shell.transcribe.save({ engine: 'online', url: 'https://api.openai.com/v1', model: 'whisper-1', tidy: true });
    expect(await ask(tidy, web.saveTranscribeTidy, 200, samples.transcribeSettings)).toMatchObject({ ok: true, value: { tidy: true } });
    expect(await ask(shell.transcribe.tidy(7, '2.mp4'), web.tidyTranscript, 200, samples.transcripts[5])).toMatchObject({ ok: true, value: { tidying: { state: 'running' } } });
  });

  test('服务没设好（428）是 unset，详情里出「去设置」；别的错照原话', async () => {
    const { shell, answer } = shellWithWire();
    const unset = shell.transcribe.start(7, '2.mp4');
    answer(TRANSCRIBE_UNSET_STATUS, { status: 'rejected', error: '请先在设置中选择识别方式' });
    expect(await unset).toEqual({ ok: false, reason: 'unset', message: '请先在设置中选择识别方式' });
    const gone = shell.transcribe.start(7, '9.mp4');
    answer(404, { status: 'rejected', error: '此收藏中已没有此视频：9.mp4' });
    expect(await gone).toEqual({ ok: false, reason: 'failed', message: '此收藏中已没有此视频：9.mp4' });
    // 几条一起转（第 04 张）没设好、点「校对」（第 05 张）没分模型也是 unset，提示条带「去设置」（防：v0.4.125 多选时只说「没开始转」、没有「去设置」）
    const many = shell.transcribe.startMany([7, 8]);
    answer(TRANSCRIBE_UNSET_STATUS, { status: 'rejected', error: '请先在设置中选择识别方式' });
    expect(await many).toMatchObject({ ok: false, reason: 'unset' });
    const tidy = shell.transcribe.tidy(7, '2.mp4');
    answer(TRANSCRIBE_UNSET_STATUS, { status: 'rejected', error: '尚未为「校对」选择模型，请在设置的「AI 功能」中选择' });
    expect(await tidy).toEqual({ ok: false, reason: 'unset', message: '尚未为「校对」选择模型，请在设置的「AI 功能」中选择' });
  });

  test('存上了才告诉听着的（详情里「请先在设置中选择识别方式」跟着变）；没存上、取消了的不告诉', async () => {
    const { shell, answer } = shellWithWire();
    const heard: boolean[] = [];
    const off = shell.transcribe.onSaved((saved) => heard.push(saved.ready));
    const draft = { engine: 'online' as const, url: 'https://api.openai.com/v1', model: 'whisper-1' };
    const refused = shell.transcribe.save(draft);
    answer(400, { status: 'rejected', error: '内容过长' });
    await refused;
    const saved = shell.transcribe.save(draft);
    answer(200, samples.transcribeSettings);
    await saved;
    off();
    const later = shell.transcribe.save(draft);
    answer(200, samples.transcribeSettings);
    await later;
    expect(heard).toEqual([true]);
  });

  test('时间戳和 内容.md 里写的一样：不到一小时 01:05，一小时以上 1:01:01', () => {
    expect([stamp(0), stamp(65.9), stamp(3661), stamp(-3)]).toEqual(['00:00', '01:05', '1:01:01', '00:00']);
  });
});
