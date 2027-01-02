// AI 模型那几条的格式（第 1 段第 22 张工单）：后台照样例写的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseAIModels, parseDrawn, parseTested } from './aiProtocol';
import { createShell, type Transport } from './shell';

test('名单：字段名换成网页的写法，密钥只说有没有', () => {
  expect(parseAIModels(samples.aiModels)).toEqual({
    models: [
      { id: 'm1a2b3c4d', name: 'Gemini 轻量', url: 'https://openrouter.ai/api/v1', model: 'google/gemini-2.5-flash-lite', hasKey: true },
      { id: 'm5e6f7a8b', name: 'Freetoken 免费', url: 'http://127.0.0.1:8317/v1', model: 'auto', hasKey: false },
      {
        id: 'm9c8d7e6f',
        name: '谷歌决策',
        url: 'https://generativelanguage.googleapis.com/v1beta',
        model: 'gemini-decision-1',
        hasKey: true,
        format: 'google',
      },
      { id: 'm0d1e2f3a', name: '画封面', url: 'https://api.openai.com/v1', model: 'gpt-image-2.6-flare', hasKey: true, image: { price: 0.24, parallel: 6 } },
      { id: 'm4b5c6d7e', name: '按意思找', url: 'https://api.openai.com/v1', model: 'text-embedding-3-small', hasKey: true, embedding: true },
    ],
    // 待定第 303 张：语义搜索用着本机那个，它不在名单里
    uses: { translate: 'm1a2b3c4d', tidyTranscript: 'codex', quickDecide: 'm9c8d7e6f', semanticSearch: 'semantic', readPictures: 'mac' },
    toAgree: ['m1a2b3c4d', 'claude'],
    // 助手第 09 张：选给每日检查的另外问一回
    toAgreeChecks: ['m1a2b3c4d'],
    // 待定第 303 张：选给语义搜索的又另外问一回，写明大约多少字
    toAgreeVectors: ['m4b5c6d7e'],
    // 图片文字第 01 张：识别图片文字默认用 Mac 自带的；换成看图的模型以前又另外问一回
    toAgreePictures: ['claude'],
    toAgreeWords: 'm9c8d7e6f',
    letters: 862000,
    // 第 07 张：模型跟着功能走，校对分给了 Codex（找不到了），选的模型照样记着
    toolModels: { tidyTranscript: 'gpt-5.5' },
    // 第 12 张：翻译选了思考深度
    efforts: { translate: 'medium' },
    local: [
      {
        id: 'claude',
        name: 'Claude Code',
        state: 'ready',
        note: '用你的 Claude 订阅',
        version: '2.1.336',
        path: '/Users/someone/.local/share/claude/versions/2.1.336',
        // 第 07 张：读到了模型名单（帮助里举的三个，再接上官方文档列的 haiku）
        models: [
          { id: 'fable', name: 'fable' },
          { id: 'opus', name: 'opus' },
          { id: 'sonnet', name: 'sonnet' },
          { id: 'haiku', name: 'haiku' },
        ],
      },
      {
        id: 'agy',
        name: 'Antigravity',
        state: 'not_logged_in',
        note: '还没登录：在终端里运行 agy 登录',
        version: '1.5.23',
        path: '/Users/someone/.local/bin/agy',
        models: [],
      },
      // 第 04 张：分给了它、上回没找到，后台照样写一行（没有版本，路径是空的）
      { id: 'codex', name: 'Codex', state: 'missing', note: '找不到了，可能已卸载或移动', version: null, path: '', models: [] },
    ],
    searching: false,
    looked: samples.aiModels.looked,
  });
});

test('本机 AI 工具（本机 AI 工具第 03 张）：报不出版本的是 null；功能可以分给本机 AI 工具；状态、字段不认得整个算读不懂', () => {
  const [claude, agy, missing] = samples.aiModels.local;
  if (!claude || !agy || !missing) throw new Error('样例里少了本机 AI 工具');
  const { version: _, ...noVersion } = agy;
  expect(parseAIModels({ ...samples.aiModels, local: [claude, noVersion, missing] })?.local[1]?.version).toBeNull();
  expect(parseAIModels({ ...samples.aiModels, uses: { translate: 'claude' } })?.uses).toEqual({ translate: 'claude' });
  // 防：分给了本机那一栏没有的编号（后台卸掉了也写一行「找不到了」，没有这一行就是不认得）
  expect(parseAIModels({ ...samples.aiModels, local: [claude, agy] })).toBeNull();
  // 防：后台多了一种状态、网页当成能用
  expect(parseAIModels({ ...samples.aiModels, local: [{ ...claude, state: 'unknown' }, agy, missing] })).toBeNull();
  expect(parseAIModels({ ...samples.aiModels, local: [{ ...claude, path: 7 }, agy, missing] })).toBeNull();
  expect(parseAIModels({ ...samples.aiModels, searching: 'yes' })).toBeNull();
  // 第 07 张：没写模型名单的（老一点的后台）当成空的；名单写得不对整个算读不懂
  const { models: ___, ...noModels } = claude;
  expect(parseAIModels({ ...samples.aiModels, local: [noModels, agy, missing] })?.local[0]?.models).toEqual([]);
  expect(parseAIModels({ ...samples.aiModels, local: [{ ...claude, models: [{ id: '', name: 'x' }] }, agy, missing] })).toBeNull();
  expect(parseAIModels({ ...samples.aiModels, local: [{ ...claude, models: 'opus' }, agy, missing] })).toBeNull();
  const { local: __, ...noLocal } = samples.aiModels;
  expect(parseAIModels(noLocal)).toBeNull();
});

test('功能用本机 AI 工具的哪个模型（第 07 张，模型跟着功能走）：没写的当成都用默认；没分给本机工具的功能不要；写得不对算读不懂', () => {
  const { tool_models: _, ...noToolModels } = samples.aiModels;
  expect(parseAIModels(noToolModels)?.toolModels).toEqual({});
  const both = { ...samples.aiModels, uses: { translate: 'claude', tidyTranscript: 'claude' }, tool_models: { translate: 'haiku', tidyTranscript: 'opus' } };
  // 防：两个功能用同一个工具时只认一个模型
  expect(parseAIModels(both)?.toolModels).toEqual({ translate: 'haiku', tidyTranscript: 'opus' });
  // 防：翻译分给网上模型，却挂着工具的模型，界面上多出一个框
  expect(parseAIModels({ ...samples.aiModels, tool_models: { translate: 'haiku' } })?.toolModels).toEqual({});
  expect(parseAIModels({ ...samples.aiModels, tool_models: { tidyTranscript: 7 } })).toBeNull();
  expect(parseAIModels({ ...samples.aiModels, tool_models: { tidyTranscript: '' } })).toBeNull();
  expect(parseAIModels({ ...samples.aiModels, tool_models: { tidyTranscript: 'gpt-5.5', summarize: 'x' } })?.toolModels).toEqual({ tidyTranscript: 'gpt-5.5' });
});

test('功能选的思考深度（第 12 张）：没写的当成都用默认；没分配的功能、这一版不认得的档不要；不是字的算读不懂', () => {
  const { efforts: _, ...noEfforts } = samples.aiModels;
  expect(parseAIModels(noEfforts)?.efforts).toEqual({});
  expect(parseAIModels({ ...samples.aiModels, efforts: { translate: 'max' } })?.efforts).toEqual({ translate: 'max' });
  // 防：后台以后多了一档，整页设置读不出来
  expect(parseAIModels({ ...samples.aiModels, efforts: { translate: 'deepest', knowledgeSplit: 'low', summarize: 'low' } })?.efforts).toEqual({});
  expect(parseAIModels({ ...samples.aiModels, efforts: { translate: 3 } })).toBeNull();
});

test('名单写得不对整个算读不懂；后台多了这一版不认的功能先不管', () => {
  const [first] = samples.aiModels.models;
  expect(parseAIModels({ ...samples.aiModels, models: [{ ...first, has_key: 'yes' }] })).toBeNull();
  expect(parseAIModels({ ...samples.aiModels, models: [{ ...first, id: '' }] })).toBeNull();
  // 防：不认识的写法当成接口模型，决策模型跑到翻译的下拉框里
  expect(parseAIModels({ ...samples.aiModels, uses: {}, models: [{ ...first, format: 'anthropic' }] })).toBeNull();
  // 图片生成模型：价钱可以不写；写得不对算读不懂（防：它混进翻译的下拉框里）
  expect(parseAIModels({ ...samples.aiModels, uses: {}, tool_models: {}, models: [{ ...first, image: {} }] })?.models[0]?.image).toEqual({});
  for (const image of [null, true, { price: '0.24' }, { price: -1 }, { parallel: 0 }, { parallel: 9 }, { parallel: 1.5 }]) {
    expect(parseAIModels({ ...samples.aiModels, uses: {}, models: [{ ...first, image }] })).toBeNull();
  }
  const { to_agree: _, ...noAgreements } = samples.aiModels;
  expect(parseAIModels(noAgreements)).toBeNull();
  const { to_agree_vectors: __, letters: ___, ...noVectors } = samples.aiModels;
  expect(parseAIModels(noVectors)).toBeNull();
  // 没有要同意的，后台不数字
  expect(parseAIModels({ ...noVectors, to_agree_vectors: [] })?.letters).toBeNull();
  expect(parseAIModels({ ...samples.aiModels, letters: '86 万' })).toBeNull();
  expect(parseAIModels({ ...samples.aiModels, uses: {}, models: [{ ...first, embedding: 'yes' }] })).toBeNull();
  // 本机那个只能给语义搜索用
  expect(parseAIModels({ ...samples.aiModels, uses: { translate: 'semantic' } })).toBeNull();
  // 防：分给了名单里没有的模型，下拉框里选着一个看不见的
  expect(parseAIModels({ ...samples.aiModels, uses: { translate: 'm99999999' } })).toBeNull();
  expect(parseAIModels({ ...samples.aiModels, uses: { translate: 'm1a2b3c4d', summarize: 'm5e6f7a8b' } })?.uses).toEqual({ translate: 'm1a2b3c4d' });
});

test('测试的结果：通的、不通的', () => {
  expect(parseTested(samples.tested)).toEqual({ ok: true, seconds: 0.8, message: '' });
  expect(parseTested(samples.testFailed)).toEqual({ ok: false, seconds: 0.25, message: '密钥无效（401）。接口返回：Incorrect API key provided' });
  expect(parseTested({ ok: true, seconds: -1, message: '' })).toBeNull();
});

test('试画的结果：画成的带着图，没画成的没有；说画成了却没有图、图不是 data: 的算读不懂', () => {
  const picture = { src: 'data:image/webp;base64,UklGRg==', width: 1536, height: 768 };
  expect(parseDrawn(samples.drawn)).toEqual({ ok: true, seconds: 23.5, message: '', picture });
  expect(parseDrawn(samples.testFailed)).toMatchObject({ ok: false, picture: null });
  expect(parseDrawn(samples.tested)).toBeNull();
  expect(parseDrawn({ ...samples.drawn, picture: { ...picture, src: 'https://example.com/a.png' } })).toBeNull();
  expect(parseDrawn({ ...samples.drawn, picture: { ...picture, height: 0 } })).toBeNull();
});

test('网页发给外框的那几条和样例一样（正文照字段比，不看先后；编号不比）', () => {
  const sent: { id: number; body?: string }[] = [];
  const transport: Transport = { post: (message) => sent.push(message as { id: number; body?: string }), listen: () => {} };
  const shell = createShell(transport);
  void shell.ai.list();
  void shell.ai.add({ name: 'Gemini 轻量', url: 'https://openrouter.ai/api/v1', model: 'google/gemini-2.5-flash-lite', key: 'sk-or-v1-0000' });
  void shell.ai.add({ name: 'Gemini 轻量 副本', url: 'https://openrouter.ai/api/v1', model: 'google/gemini-2.5-flash-lite', keyFrom: 'm1a2b3c4d' });
  // 编辑时密钥框留空：正文里不写 key（写了空的是删掉密钥）
  void shell.ai.edit({ id: 'm1a2b3c4d', name: 'Gemini 快', url: 'https://openrouter.ai/api/v1', model: 'google/gemini-2.5-flash' });
  void shell.ai.use('translate', 'm1a2b3c4d');
  void shell.ai.use('tidyTranscript', 'claude', { toolModel: 'haiku', effort: 'high' });
  const bailian = 'https://ws-1.cn-beijing.maas.aliyuncs.com/compatible-mode/v1';
  void shell.ai.add({ name: '百炼', url: bailian, model: 'decision-model', key: 'sk-0000', format: 'typesafe' });
  void shell.ai.use('quickDecide', 'm1a2b3c4d', { agree: true });
  void shell.ai.test({ url: 'https://generativelanguage.googleapis.com/v1beta', model: 'gemini-decision-1', id: 'm9c8d7e6f', format: 'google' });
  void shell.ai.test({ url: 'https://openrouter.ai/api/v1', model: 'google/gemini-2.5-flash', id: 'm1a2b3c4d' });
  const drawer = { url: 'https://api.openai.com/v1', model: 'gpt-image-2.6-flare' };
  void shell.ai.add({ ...drawer, name: '画封面', key: 'sk-0000', image: { price: 0.24 } });
  void shell.ai.draw({ ...drawer, id: 'm0d1e2f3a' });
  const vectors = { url: 'https://api.openai.com/v1', model: 'text-embedding-3-small', embedding: true as const };
  void shell.ai.add({ ...vectors, name: '按意思找', key: 'sk-0000' });
  void shell.ai.use('semanticSearch', 'm4b5c6d7e', { agree: true });
  void shell.ai.test({ ...vectors, id: 'm4b5c6d7e' });
  void shell.ai.remove('m1a2b3c4d');
  void shell.ai.findLocal(true);
  const plain = (message: { id: number; body?: string }) => ({ ...message, id: 0, ...(message.body !== undefined && { body: JSON.parse(message.body) as unknown }) });
  const web = samples.webToShell;
  // 第一条是外框一接上就说的 ready
  expect(sent.slice(1).map(plain)).toEqual(
    [web.requestAIModels, web.addAIModel, web.copyAIModel, web.editAIModel, web.useAIModel, web.useLocalTool, web.addDecisionModel,
      web.useQuickDecide, web.testDecisionModel, web.testAIModel, web.addImageModel, web.drawImage, web.addVectorModel,
      web.useVectors, web.testVectorModel, web.removeAIModel,
      web.findLocalAI].map(plain),
  );
});
