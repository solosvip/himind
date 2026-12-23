// 假外框照后台的样子回设置「视频转写」那一组（app/Sources/Agent/Transcribe/SpeechSettings.swift，视频转文字第 01 张）：
// 读、存（密钥只记在这里，回话里只说有没有；什么时候转，第 04 张；转完整理，第 05 张）、试一下（照填的说通不通、哪一项不对）。
// 新装的样子：还没选用什么转、自己点了才转、不整理。选了本机模型（第 03 张）：本地语音识别（fakeLocal.ts 的 asr）下好了、开着才算设好。
// 详情里点「转写」在 fakeVideo.ts（它认得详情里的视频），问这里差什么（transcribeMissing）。
import {
  TRANSCRIBE_ENGINES,
  TRANSCRIBE_MAX_FIELD,
  TRANSCRIBE_SETTINGS_PATH,
  TRANSCRIBE_TEST_PATH,
  TRANSCRIBE_UNSET,
  TRANSCRIBE_WHENS,
  type TranscribeEngine,
  type TranscribeWhen,
} from '../transcribeProtocol';

type Reply = { status: number; body: unknown };

export interface FakeTranscribeControls {
  engine: TranscribeEngine | null;
  url: string;
  model: string;
  /** 钥匙串里的密钥（null 是没有） */
  key: string | null;
  when: TranscribeWhen;
  /** 转完用 AI 模型整理 */
  tidy: boolean;
  /** 外文的转完翻成中文（待定第 29 张）：假外框只记着，转完不自己翻（自己翻在后台的检查里查），检查照它编文字稿 */
  translate: boolean;
  /** 试一下要等多久（毫秒） */
  testWait: number;
  /** 试过哪几回（按先后） */
  tested: { url: string; model: string; key?: string }[];
}

/** 本地语音识别现在什么样（fakeLocal.ts 记的那一份） */
export type FakeAsr = { state: string; on: boolean };

/** 差什么：和后台一样，选了网上的、地址是 http/https、模型名填了，或者选了本机模型、下好了开着，是 null；不然是后台会说的那句
 * （TranscribeAPI 的 noEngine、noLocal、localOff） */
export function transcribeMissing(controls: FakeTranscribeControls, asr: FakeAsr): string | null {
  if (controls.engine === 'local') return asr.state !== 'ready' ? FAKE_NO_LOCAL : asr.on ? null : FAKE_LOCAL_OFF;
  return controls.engine === 'online' && isWeb(controls.url) && controls.model !== '' ? null : TRANSCRIBE_UNSET;
}

const FAKE_NO_LOCAL = '本地语音识别尚未下载，请在设置的「模型」中下载';
const FAKE_LOCAL_OFF = '本地语音识别未开启，请在设置的「模型」中开启';

const isWeb = (url: string) => /^https?:\/\/[^/\s]+/i.test(url.trim());
const no = (status: number, error: string): Reply => ({ status, body: { error } });

export function fakeTranscribe(asr: () => FakeAsr) {
  const controls: FakeTranscribeControls = { engine: null, url: '', model: '', key: null, when: 'manual', tidy: false, translate: false, testWait: 400, tested: [] };

  const wire = (): Reply => {
    const missing = transcribeMissing(controls, asr());
    return {
      status: 200,
      body: {
        ...(controls.engine && { engine: controls.engine }),
        url: controls.url,
        model: controls.model,
        has_key: controls.key !== null,
        ready: missing === null,
        ...(missing && { missing }),
        when: controls.when,
        tidy: controls.tidy,
        translate: controls.translate,
      },
    };
  };

  function save(body: string | undefined): Reply {
    const fields = JSON.parse(body ?? '{}') as Record<string, unknown>;
    const unknown = Object.keys(fields).find((one) => !['engine', 'url', 'model', 'key', 'when', 'tidy', 'translate'].includes(one));
    if (unknown) return no(400, `不认识的一项：${unknown}`);
    const engine = fields.engine ?? null;
    if (engine !== null && !TRANSCRIBE_ENGINES.some((one) => one === engine)) return no(400, 'engine 只能写 online 或 local');
    if (fields.when !== undefined && !TRANSCRIBE_WHENS.some((one) => one === fields.when)) return no(400, 'when 只能写 manual 或 downloaded');
    if (fields.tidy !== undefined && typeof fields.tidy !== 'boolean') return no(400, 'tidy 要写 true（自动校对）或 false，或者不写');
    if (fields.translate !== undefined && typeof fields.translate !== 'boolean') return no(400, 'translate 要写 true（自动翻译）或 false，或者不写');
    if (typeof fields.url !== 'string' || typeof fields.model !== 'string') return no(400, 'url、model 要写成文字');
    const [url, model] = [fields.url.trim(), fields.model.trim()];
    if ([url, model, String(fields.key ?? '')].some((one) => one.length > TRANSCRIBE_MAX_FIELD)) return no(400, '内容过长');
    if (url && !isWeb(url)) return no(400, '接口地址应以 http:// 或 https:// 开头，例如 https://api.openai.com/v1');
    Object.assign(controls, { engine: engine as TranscribeEngine | null, url, model });
    if (typeof fields.key === 'string') controls.key = fields.key.trim() || null;
    if (fields.when !== undefined) controls.when = fields.when as TranscribeWhen;
    if (typeof fields.tidy === 'boolean') controls.tidy = fields.tidy;
    if (typeof fields.translate === 'boolean') controls.translate = fields.translate;
    return wire();
  }

  /** 照填的试：地址不对、密钥是 sk-wrong、模型名是 nope 时各说哪一项不对 */
  function test(body: string | undefined): Promise<Reply> {
    const fields = JSON.parse(body ?? '{}') as { url?: string; model?: string; key?: string };
    const trial = { url: String(fields.url ?? ''), model: String(fields.model ?? ''), ...(fields.key !== undefined && { key: fields.key }) };
    controls.tested.push(trial);
    const key = trial.key ?? controls.key;
    const seconds = controls.testWait / 1000;
    const failed = (field: 'url' | 'model' | 'key', message: string) => ({ ok: false, seconds, message, field });
    const result = !isWeb(trial.url)
      ? failed('url', '接口地址应以 http:// 或 https:// 开头，例如 https://api.openai.com/v1')
      : key === 'sk-wrong'
        ? failed('key', '密钥无效或没有权限（401）。接口返回：Incorrect API key provided')
        : trial.model === 'nope' || !trial.model.trim()
          ? failed('model', `接口地址或模型名有误（404）。接口返回：The model \`${trial.model}\` does not exist`)
          : { ok: true, seconds, message: '' };
    return new Promise((resolve) => setTimeout(() => resolve({ status: 200, body: result }), controls.testWait));
  }

  return {
    controls,
    routes: {
      [TRANSCRIBE_SETTINGS_PATH]: { GET: wire, POST: save },
      [TRANSCRIBE_TEST_PATH]: { POST: test },
    } as Record<string, Record<string, (body: string | undefined) => Reply | Promise<Reply>>>,
  };
}
