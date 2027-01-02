// 假外框里 AI 模型那几条（第 1 段第 22 张工单，照后台 app/Sources/Agent/AI/AIModelBook.swift 的样子回）：名单、分配、密钥都记在内存里，刷新复原。
// 「测试」不真去问，照填的演：地址不像地址、模型名空着照后台那样说；本机 9 号端口是「那边没开着」；网上的没带密钥或密钥里有 wrong 是「密钥不对」；
// 模型名里有 missing 是「模型名不对」；别的都通，0.8 秒。检查经 window.__fakeShell.ai 摆布：一上来有哪几个模型、外文翻译用哪个、改的时候回什么错。
// 本机 AI 工具那一栏在 fakeLocalTools（ai.local），一上来一个都没有。用 ChatGPT 订阅在 fakeChatGPT（ai.chatgpt），一上来没登录；
// 小样写 ?chatgpt=in、limit、expired 时翻译一上来就分给 ChatGPT、用 GPT-5.5 mini。
// 语义搜索（待定第 303 张）和后台一样：没选过的，本机那个下好、开着就算用着它；选了「不使用」存成 off，名单里不列。本机那个的样子在 fakeLocal，借来看。
import {
  AI_DRAW_PATH,
  AI_EDIT_PATH,
  AI_EFFORTS,
  AI_FEATURES,
  AI_FIND_LOCAL_PATH,
  AI_MAX_NAME,
  AI_MODELS_PATH,
  AI_PATHS,
  AI_REMOVE_PATH,
  AI_TEST_PATH,
  AI_USE_PATH,
  DECISION_FORMATS,
  LOCAL_PICTURES_ID,
  LOCAL_VECTORS_ID,
  MAC_PICTURES_ID,
  type AIDrawing,
  type AIEffort,
  type AIFeature,
  type DecisionFormat,
} from '../aiProtocol';
import { CHATGPT_ID } from '../chatgptProtocol';
import type { LocalModel } from '../localProtocol';
import { chatgptScene, fakeChatGPT, type FakeChatGPTControls } from './fakeChatGPT';
import { fakeLocalTools, type FakeLocalControls } from './fakeLocalTools';
import { pause } from './pace';
import { picture } from './pictures';

interface FakeModel {
  id: string;
  name: string;
  url: string;
  model: string;
  /** 决策模型照哪家的写法（接口模型没有） */
  format?: DecisionFormat;
  /** 画图的模型才有 */
  image?: AIDrawing;
  /** 向量模型才有 */
  embedding?: true;
}

export interface FakeAIControls {
  models: FakeModel[];
  /** 模型的 id → 钥匙串里的密钥 */
  keys: Record<string, string>;
  uses: Partial<Record<AIFeature, string>>;
  /** 分给本机 AI 工具的功能用它的哪个模型（用默认的不写） */
  toolModels: Partial<Record<AIFeature, string>>;
  /** 功能选的思考深度（用默认的不写） */
  efforts: Partial<Record<AIFeature, AIEffort>>;
  /** 同意过发给谁（域名，或者本机 AI 工具、ChatGPT 的编号） */
  agreed: string[];
  /** 每日检查另记一份：发的比自动归类多 */
  agreedChecks: string[];
  /** 语义搜索又是一份：全部收藏和知识库的文字都发过去 */
  agreedVectors: string[];
  agreedPictures: string[];
  /** 归类选的那个是以前同意的，那句里还没有图片中的文字：再同意一回就没了 */
  wordsHeld: boolean;
  /** 选给语义搜索时试了不行，后台回这句（null 是试通了） */
  vectorProblem: string | null;
  /** 加、改、删、分配时后台回这句错（null 是照常） */
  reject: string | null;
  /** 收到的正文（路和正文） */
  asked: { path: string; body: unknown }[];
  /** 试画出来的那张多宽多高；problem 摆了就画不成、照它的原话 */
  drawing: { width: number; height: number; problem: string | null };
  /** 本机 AI 工具 */
  local: FakeLocalControls;
  /** 用 ChatGPT 订阅 */
  chatgpt: FakeChatGPTControls;
}

type Reply = { status: number; body: unknown };

const BAD_URL = '接口地址应以 http:// 或 https:// 开头，例如 https://openrouter.ai/api/v1';
const NO_MODEL = '请填写模型名，例如 google/gemini-2.5-flash-lite';
const GONE: Reply = { status: 404, body: { error: '此模型不存在，可能已被删除' } };

const isURL = (url: string) => {
  try {
    const parsed = new URL(url);
    return (parsed.protocol === 'http:' || parsed.protocol === 'https:') && parsed.hostname !== '';
  } catch {
    return false;
  }
};
const isLocal = (url: string) => /\/\/(127\.0\.0\.1|localhost)([:/]|$)/.test(url);

/** 语义搜索这会儿找谁算：接口的向量模型写名字，本机那个是空的，用不了是 null */
type Meaning = { online?: string } | null;
const OFF = 'off';
/** 识别图片文字用的本机那两样 */
const OWN_PICTURES: readonly string[] = [MAC_PICTURES_ID, LOCAL_PICTURES_ID];

/** onUse：换了别的页上要写明的模型（整理提示词、自动归类、每日检查），和后台一样说一声；own 是本机那个语义搜索的模型 */
export function fakeAI(onUse: (feature: AIFeature) => void, own: () => Pick<LocalModel, 'state' | 'on'>): {
  controls: FakeAIControls;
  /** 这里回的几条路：AI 模型的，加上 ChatGPT 订阅的 */
  paths: readonly string[];
  /** 翻译分给了谁、能不能问（分给 ChatGPT 的，没登录当成没分） */
  translator(): string | undefined;
  /** 语义搜索找谁算；turnedOn 是在「本地模型」里打开了它，「不使用」不算了 */
  vectors: { meaning(): Meaning; turnedOn(): void };
  answer(method: string, path: string, body: string | undefined): Promise<Reply> | null;
} {
  const tools = fakeLocalTools();
  const scene = chatgptScene(location.search);
  const chatgpt = fakeChatGPT(scene);
  const onChatGPT = scene === 'in' || scene === 'limit' || scene === 'expired';
  // 和新原型一样的三个：网上两个带密钥，本机一个不带；外文翻译用第一个
  const controls: FakeAIControls = {
    models: [
      { id: 'm00000001', name: 'Gemini 轻量', url: 'https://openrouter.ai/api/v1', model: 'google/gemini-2.5-flash-lite' },
      { id: 'm00000002', name: 'Claude 强', url: 'https://api.anthropic.com/v1', model: 'claude-opus-5-5' },
      { id: 'm00000003', name: 'Freetoken 免费', url: 'http://127.0.0.1:8317/v1', model: 'auto' },
    ],
    keys: { m00000001: 'sk-or-fake-1', m00000002: 'sk-ant-fake-2' },
    uses: { readPictures: MAC_PICTURES_ID, translate: onChatGPT ? CHATGPT_ID : 'm00000001',
      ...(new URLSearchParams(location.search).has('check') && { dailyCheck: 'm00000002' }) },
    toolModels: onChatGPT ? { translate: 'gpt-5.5-mini' } : {},
    efforts: {},
    agreed: [],
    agreedChecks: [],
    agreedVectors: [],
    agreedPictures: [],
    wordsHeld: false,
    vectorProblem: null,
    reject: null,
    asked: [],
    drawing: { width: 1536, height: 768, problem: null },
    local: tools.controls,
    chatgpt: chatgpt.controls,
  };
  // ChatGPT 和后台一样一直认得（没登录也能分给它，问的时候再说没登录）
  const known = (id: string) => controls.models.some((one) => one.id === id) || tools.knows(id) || id === CHATGPT_ID;
  const onTool = (feature: string) => {
    const id = controls.uses[feature as AIFeature];
    return id !== undefined && !controls.models.some((one) => one.id === id) && (tools.knows(id) || id === CHATGPT_ID);
  };
  let next = 4;
  /** 选给快速决策以前还要同意的（和后台一样：开在这台电脑上的不用） */
  const needsAgreement = (id: string, agreed = controls.agreed) => {
    const model = controls.models.find((one) => one.id === id);
    const to = !model ? id : isLocal(model.url) ? null : new URL(model.url).hostname;
    return to !== null && !agreed.includes(to);
  };

  const vectors = {
    meaning(): Meaning {
      const id = controls.uses.semanticSearch, online = controls.models.find((one) => one.id === id);
      if (online) return { online: online.name };
      return id !== OFF && own().state === 'ready' && own().on ? {} : null;
    },
    turnedOn() {
      if (controls.uses.semanticSearch === OFF) delete controls.uses.semanticSearch;
    },
  };

  const present = (): Reply => {
    const kind = (id: string) => controls.models.find((one) => one.id === id);
    const meaning = vectors.meaning(), asks = controls.models.filter((one) => one.embedding && needsAgreement(one.id, controls.agreedVectors));
    const found = tools.present(Object.values(controls.uses)
      .filter((id) => id !== CHATGPT_ID && !OWN_PICTURES.includes(id!) && !controls.models.some((one) => one.id === id)) as string[]);
    const everyone = [...controls.models.map((one) => one.id), ...found.local.map((one) => one.id), CHATGPT_ID];
    const body = {
      models: controls.models.map((one) => ({ ...one, has_key: controls.keys[one.id] !== undefined })),
      uses: {
        ...Object.fromEntries(Object.entries(controls.uses)
          .filter(([feature, id]) => known(id!) || (feature === 'readPictures' && OWN_PICTURES.includes(id!)))),
        ...(meaning && !meaning.online && { semanticSearch: LOCAL_VECTORS_ID }),
      },
      // 选的模型只给分给本机 AI 工具的功能写
      tool_models: Object.fromEntries(Object.entries(controls.toolModels).filter(([feature]) => onTool(feature))),
      efforts: Object.fromEntries(Object.entries(controls.efforts).filter(([feature]) => controls.uses[feature as AIFeature])),
      ...found,
      to_agree: everyone.filter((id) => !kind(id)?.image && !kind(id)?.embedding && needsAgreement(id)),
      to_agree_checks: everyone.filter((id) => !kind(id)?.image && !kind(id)?.embedding && needsAgreement(id, controls.agreedChecks)),
      to_agree_vectors: asks.map((one) => one.id),
      to_agree_pictures: everyone.filter((id) => !kind(id)?.image && !kind(id)?.embedding && !kind(id)?.format && needsAgreement(id, controls.agreedPictures)),
      ...(asks.length && { letters: 862_000 }),
      ...(controls.wordsHeld && controls.uses.quickDecide && { to_agree_words: controls.uses.quickDecide }),
    };
    return { status: 200, body };
  };
  const bad = (error: string): Reply => ({ status: 400, body: { error } });

  /** 和后台一样整理一遍：两头的空格去掉，名称空着用模型名 */
  function cleaned(fields: Record<string, unknown>): { model: FakeModel } | { refused: Reply } {
    const url = String(fields.url ?? '').trim();
    const model = String(fields.model ?? '').trim();
    const typed = String(fields.name ?? '').trim();
    const refused = (error: string) => ({ refused: bad(error) });
    if (!url) return refused('请填写接口地址，例如 https://openrouter.ai/api/v1');
    if (!isURL(url)) return refused(BAD_URL);
    if (!model) return refused(NO_MODEL);
    if (typed.length > AI_MAX_NAME) return refused(`名称最多 ${AI_MAX_NAME} 个字`);
    if (typeof fields.key === 'string' && /\n/.test(fields.key.trim())) return refused('密钥不能包含换行');
    const format = DECISION_FORMATS.find((one) => one === fields.format);
    const kind = {
      ...(format && { format }),
      ...(fields.image ? { image: fields.image } : {}),
      ...(fields.embedding === true && { embedding: true as const }),
    };
    return { model: { id: String(fields.id ?? ''), name: typed || model.slice(0, AI_MAX_NAME), url, model, ...kind } };
  }

  /** 试画一张：连不连得上照「测试」那样演 */
  function draw(fields: Record<string, unknown>): Reply {
    const tested = test(fields).body as { ok: boolean };
    if (!tested.ok) return { status: 200, body: tested };
    const { width, height, problem } = controls.drawing;
    if (problem) return { status: 200, body: { ok: false, seconds: 4.2, message: problem } };
    return { status: 200, body: { ok: true, seconds: 23.4, message: '', picture: { src: picture(3, width, height), width, height } } };
  }

  function test(fields: Record<string, unknown>): Reply {
    const url = String(fields.url ?? '').trim();
    const model = String(fields.model ?? '').trim();
    const fail = (message: string, seconds = 0.3): Reply => ({ status: 200, body: { ok: false, seconds, message } });
    if (!isURL(url)) return fail(BAD_URL, 0);
    if (!model) return fail(NO_MODEL, 0);
    const host = new URL(url).hostname;
    if (/:9(\/|$)/.test(url)) return fail(`无法连接 ${host}，该服务可能未启动（本机模型需先打开）`);
    const typed = typeof fields.key === 'string' ? fields.key.trim() : '';
    const key = typed || (typeof fields.id === 'string' ? controls.keys[fields.id] : undefined);
    if (!isLocal(url) && (!key || key.includes('wrong'))) return fail('密钥无效（401）。接口返回：Incorrect API key provided');
    if (model.includes('missing')) return fail(`接口地址或模型名有误（404）。接口返回：The model \`${model}\` does not exist`);
    return { status: 200, body: { ok: true, seconds: 0.8, message: '' } };
  }

  /** 给语义搜索选用哪个：本机那个没开的替他打开；接口的先要同意，再真试一回 */
  function useVectors(id: string | null, agree: boolean): Reply {
    if (id === LOCAL_VECTORS_ID) {
      if (own().state !== 'ready') return { status: 409, body: { error: '本地模型尚未下载，请先在「模型」中下载语义搜索的模型' } };
      Object.assign(own(), { on: true });
      delete controls.uses.semanticSearch;
      return present();
    }
    const model = controls.models.find((one) => one.id === id);
    if (id !== null && !model) return GONE;
    if (model && !model.embedding) return bad('语义搜索只能使用向量模型');
    if (model && needsAgreement(model.id, controls.agreedVectors)) {
      if (!agree) return { status: 409, body: { error: '语义搜索会把全部收藏和知识库的文字发给它，需要你先同意' } };
      controls.agreedVectors = [...controls.agreedVectors, new URL(model.url).hostname];
    }
    if (model && controls.vectorProblem) return bad(controls.vectorProblem);
    controls.uses = { ...controls.uses, semanticSearch: id ?? OFF };
    return present();
  }

  function answerNow(method: string, path: string, fields: Record<string, unknown>): Reply {
    if (method === 'GET' && path === AI_MODELS_PATH) return present();
    if (method !== 'POST') return { status: 405, body: { error: `${path} 不收 ${method}` } };
    const local = typeof fields.id === 'string' && !controls.models.some((one) => one.id === fields.id) && tools.knows(fields.id) ? fields.id : null;
    if (path === AI_TEST_PATH && fields.id === CHATGPT_ID) return { status: 200, body: chatgpt.test() };
    if (path === AI_TEST_PATH) return local ? { status: 200, body: tools.test(local) } : test(fields);
    if (path === AI_DRAW_PATH) return draw(fields);
    if (path === AI_FIND_LOCAL_PATH) {
      tools.find();
      return present();
    }
    if (controls.reject) return { status: 500, body: { error: controls.reject } };
    if (path === AI_MODELS_PATH || path === AI_EDIT_PATH) {
      const result = cleaned(fields);
      if ('refused' in result) return result.refused;
      const { model } = result;
      const key = typeof fields.key === 'string' ? fields.key.trim() : undefined;
      if (path === AI_MODELS_PATH) {
        const id = `m${String(next++).padStart(8, '0')}`;
        controls.models = [...controls.models, { ...model, id }];
        const copied = key === undefined && typeof fields.key_from === 'string' ? controls.keys[fields.key_from] : undefined;
        // 头一个图片生成模型直接给「重做封面」用
        if (model.image && !controls.uses.projectCover) controls.uses = { ...controls.uses, projectCover: id };
        if (key || copied) controls.keys = { ...controls.keys, [id]: (key || copied)! };
        return present();
      }
      const before = controls.models.find((one) => one.id === model.id);
      if (!before) return GONE;
      controls.models = controls.models.map((one) => (one.id === model.id ? model : one));
      if (controls.uses.quickDecide === model.id && needsAgreement(model.id)) delete controls.uses.quickDecide;
      // 换了一家、换了模型：算出来的对不上了，语义搜索先空出来
      if (controls.uses.semanticSearch === model.id && (before.url !== model.url || before.model !== model.model)) controls.uses.semanticSearch = OFF;
      if (key !== undefined) {
        const { [model.id]: _, ...rest } = controls.keys;
        controls.keys = key ? { ...rest, [model.id]: key } : rest;
      }
      return present();
    }
    if (path === AI_REMOVE_PATH) {
      const id = String(fields.id ?? '');
      if (!controls.models.some((one) => one.id === id)) return GONE;
      controls.models = controls.models.filter((one) => one.id !== id);
      const { [id]: _, ...rest } = controls.keys;
      controls.keys = rest;
      if (controls.uses.semanticSearch === id) controls.uses.semanticSearch = OFF;
      controls.uses = Object.fromEntries(Object.entries(controls.uses).filter(([, one]) => one !== id));
      return present();
    }
    if (path === AI_USE_PATH) {
      const feature = AI_FEATURES.find((one) => one === fields.feature);
      if (!feature) return bad(`不认识的功能：${String(fields.feature)}`);
      const model = fields.model;
      const toolModel = tools.model(fields.tool_model);
      if (toolModel === undefined) return bad('模型名不能以「-」开头，也不能有空格、换行');
      const { [feature]: _, ...others } = controls.toolModels;
      controls.toolModels = others;
      const effort = AI_EFFORTS.find((one) => one === fields.effort);
      if (fields.effort !== undefined && !effort) return bad(`effort 要写 ${AI_EFFORTS.join('、')} 里的一个`);
      const { [feature]: ___, ...quiet } = controls.efforts;
      controls.efforts = quiet;
      if (feature === 'semanticSearch') return useVectors(typeof model === 'string' ? model : null, fields.agree === true);
      if (feature === 'readPictures' && OWN_PICTURES.includes(String(model))) {
        controls.uses = { ...controls.uses, readPictures: String(model) };
        return present();
      }
      if (model === null || model === undefined) {
        const { [feature]: __, ...rest } = controls.uses;
        controls.uses = rest;
      } else {
        const id = String(model);
        if (!known(id)) return GONE;
        if (controls.models.find((one) => one.id === id)?.embedding) return bad('向量模型只能用于语义搜索');
        const draws = !!controls.models.find((one) => one.id === id)?.image;
        if (draws !== (feature === 'projectCover')) return bad(draws ? '图片生成模型不能用于这项功能' : '重做封面只能使用图片生成模型');
        if (feature !== 'quickDecide' && controls.models.find((one) => one.id === id)?.format) return bad('决策模型只能用于自动归类');
        const book = feature === 'quickDecide' ? 'agreed' : feature === 'dailyCheck' ? 'agreedChecks' : feature === 'readPictures' ? 'agreedPictures' : null;
        if (book && needsAgreement(id, controls[book])) {
          const what = { agreed: '自动归类和挑拆解方向会把收藏的文字发给它', agreedChecks: '每日检查会把新存的收藏、提示词和知识库新写的句子发给它',
            agreedPictures: '识别图片文字会把收藏的图片发给它' }[book];
          if (fields.agree !== true) return { status: 409, body: { error: `${what}，需要你先同意` } };
          const to = controls.models.find((one) => one.id === id);
          controls[book] = [...controls[book], to ? new URL(to.url).hostname : id];
        }
        controls.uses = { ...controls.uses, [feature]: id };
        if (feature === 'quickDecide' && fields.agree === true) controls.wordsHeld = false;
        if (effort) controls.efforts = { ...controls.efforts, [feature]: effort };
        if (toolModel && onTool(feature)) controls.toolModels = { ...controls.toolModels, [feature]: toolModel };
      }
      if (feature === 'promptGather' || feature === 'quickDecide' || feature === 'dailyCheck') onUse(feature);
      return present();
    }
    return { status: 404, body: { error: `没有这个接口：${path}` } };
  }

  return {
    controls,
    paths: [...AI_PATHS, ...chatgpt.paths],
    vectors,
    translator() {
      const id = controls.uses.translate;
      return id === CHATGPT_ID ? (chatgpt.ready() ? id : undefined) : controls.models.find((one) => one.id === id)?.id;
    },
    answer(method, path, raw) {
      if (chatgpt.paths.includes(path)) return Promise.resolve(chatgpt.answer(method, path));
      if (!AI_PATHS.includes(path)) return null;
      let fields: Record<string, unknown> = {};
      try {
        const parsed: unknown = raw ? JSON.parse(raw) : {};
        if (typeof parsed === 'object' && parsed !== null) fields = parsed as Record<string, unknown>;
      } catch {
        return Promise.resolve(bad('正文不是合法的 JSON'));
      }
      if (method === 'POST') controls.asked.push({ path, body: fields });
      const reply = answerNow(method, path, fields);
      if (path === AI_TEST_PATH) return pause('aiTest').then(() => reply);
      if (path === AI_DRAW_PATH) return pause('aiDraw').then(() => reply);
      return new Promise((resolve) => setTimeout(() => resolve(reply), 0));
    },
  };
}
