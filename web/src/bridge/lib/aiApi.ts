// AI 模型那几条怎么发（后台的 AIModelAPI，第 22 张工单，aiProtocol.ts）。shell.ts 把它要的几样（要一回、改一回）交过来。
import {
  AI_DRAW_PATH,
  AI_EDIT_PATH,
  AI_FIND_LOCAL_PATH,
  AI_MODELS_PATH,
  AI_REMOVE_PATH,
  AI_TEST_PATH,
  AI_USE_PATH,
  draftBody,
  parseAIModels,
  parseDrawn,
  parseTested,
  trialBody,
  type AIDraft,
  type AIDrawn,
  type AIFeature,
  type AIModels,
  type AITested,
  type AITrial,
} from './aiProtocol';
import type { Result } from './shell';

/** AI 模型：名单、加改删、给功能分配、试一下能不能连上。
 * 密钥只往后台送、从不回到网页（名单里只说有没有）；test 照框里填的试，还没存也能试，连不上也是 ok，原因在 AITested 里 */
export interface AIApi {
  list(): Promise<Result<AIModels>>;
  add(draft: AIDraft): Promise<Result<AIModels>>;
  edit(draft: AIDraft & { id: string }): Promise<Result<AIModels>>;
  remove(id: string): Promise<Result<AIModels>>;
  /** 这个功能用哪个模型；null 是先不用。分给本机 AI 工具时 toolModel 是用它的哪个模型（不写、写空是它自己的默认）。
   * 选给快速决策、编号在 toAgree 里的，用户点了同意才写 agree，不写后台不收 */
  use(feature: AIFeature, model: string | null, toolModel?: string, agree?: boolean): Promise<Result<AIModels>>;
  test(trial: AITrial): Promise<Result<AITested>>;
  /** 照填的画一张试试，要花一张图的钱、等一两分钟；没画成也是 ok，原因在 AIDrawn 里 */
  draw(trial: Omit<AITrial, 'format'>): Promise<Result<AIDrawn>>;
  /** 叫后台找一遍本机 AI 工具：打开设置「模型」时快找，点「重新找」时 deep（找得更深）。
   * 回的名单本机那一栏先是上次的、searching 是 true；隔一会儿 list 一次，searching 变回 false 就是找完了 */
  findLocal(deep: boolean): Promise<Result<AIModels>>;
}

export interface AIWire {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  send<T>(method: 'PUT' | 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
}

export function aiApi({ get, send }: AIWire): AIApi {
  return {
    list: () => get(AI_MODELS_PATH, [], parseAIModels, 'AI 模型'),
    add: (draft) => send('POST', AI_MODELS_PATH, draftBody(draft), parseAIModels, 'AI 模型'),
    edit: (draft) => send('POST', AI_EDIT_PATH, draftBody(draft), parseAIModels, 'AI 模型'),
    remove: (id) => send('POST', AI_REMOVE_PATH, { id }, parseAIModels, 'AI 模型'),
    use: (feature, model, toolModel, agree) =>
      send(
        'POST',
        AI_USE_PATH,
        { feature, model, ...(toolModel !== undefined && { tool_model: toolModel }), ...(agree && { agree }) },
        parseAIModels,
        'AI 模型',
      ),
    test: (trial) => send('POST', AI_TEST_PATH, trialBody(trial), parseTested, '测试的结果'),
    draw: (trial) => send('POST', AI_DRAW_PATH, trialBody(trial), parseDrawn, '试画的结果'),
    findLocal: (deep) => send('POST', AI_FIND_LOCAL_PATH, { deep }, parseAIModels, 'AI 模型'),
  };
}
