// 用 ChatGPT 订阅那几条的格式（本机 AI 工具第 05 张）：后台照样例写的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseAIModels } from './aiProtocol';
import { parseChatGPTStarted, parseChatGPTState } from './chatgptProtocol';
import { createShell, type Transport } from './shell';

test('登录状态：登录着的写哪个账号、能用的模型；没登录的写为什么，没写的是 null', () => {
  expect(parseChatGPTState(samples.chatgpt)).toEqual({
    signedIn: true,
    email: 'someone@example.com',
    planOff: false,
    signingIn: false,
    problem: null,
    models: [
      { id: 'gpt-5.5', name: 'GPT-5.5' },
      { id: 'gpt-5.5-mini', name: 'GPT-5.5 mini' },
    ],
  });
  expect(parseChatGPTState(samples.chatgptProblem)).toEqual({
    signedIn: false,
    email: null,
    planOff: false,
    signingIn: false,
    problem: 'ChatGPT 的登录过期了，请到设置「模型」里重新登录',
    models: [],
  });
});

test('开始登录：回登录页地址和那时的状态（正在等浏览器那边）；地址不是 https 的不认', () => {
  expect(parseChatGPTStarted(samples.chatgptStarted)).toEqual({
    url: 'https://auth.openai.com/api/accounts/authorize?client_id=dynamic_agent_client&state=abc',
    state: { signedIn: false, email: null, planOff: false, signingIn: true, problem: null, models: [] },
  });
  // 防：后台回了一个本机或别的协议的地址，网页照样叫浏览器打开
  expect(parseChatGPTStarted({ ...samples.chatgptStarted, url: 'http://127.0.0.1:9/x' })).toBeNull();
  expect(parseChatGPTStarted({ ...samples.chatgptStarted, url: 'javascript:alert(1)' })).toBeNull();
});

test('写得不对整个算读不懂', () => {
  expect(parseChatGPTState({ ...samples.chatgpt, signed_in: 'yes' })).toBeNull();
  expect(parseChatGPTState({ ...samples.chatgpt, email: 7 })).toBeNull();
  expect(parseChatGPTState({ ...samples.chatgpt, models: [{ id: '', name: 'x' }] })).toBeNull();
  const { signing_in: _, ...noSigning } = samples.chatgpt;
  expect(parseChatGPTState(noSigning)).toBeNull();
});

test('AI 模型名单：功能能分给 ChatGPT，选它的哪个模型跟着功能记（防：分给 ChatGPT 以后整份名单读不懂、设置页空掉）', () => {
  const chosen = { ...samples.aiModels, uses: { translate: 'chatgpt' }, tool_models: { translate: 'gpt-5.5-mini' } };
  expect(parseAIModels(chosen)?.uses).toEqual({ translate: 'chatgpt' });
  expect(parseAIModels(chosen)?.toolModels).toEqual({ translate: 'gpt-5.5-mini' });
});

test('网页发给外框的那几条和样例一样（正文照字段比；编号不比）', () => {
  const sent: { id: number; body?: string }[] = [];
  const transport: Transport = { post: (message) => sent.push(message as { id: number; body?: string }), listen: () => {} };
  const shell = createShell(transport);
  void shell.chatgpt.state();
  void shell.chatgpt.signIn();
  void shell.chatgpt.cancel();
  void shell.chatgpt.signOut();
  void shell.ai.use('translate', 'chatgpt', { toolModel: 'gpt-5.5-mini' });
  const plain = (message: { id: number; body?: string }) => ({
    ...message,
    id: 0,
    ...(message.body !== undefined && { body: JSON.parse(message.body) as unknown }),
  });
  const web = samples.webToShell;
  // 第一条是外框一接上就说的 ready
  expect(sent.slice(1).map(plain)).toEqual([web.chatgptState, web.chatgptSignIn, web.chatgptCancel, web.chatgptSignOut, web.useChatGPT].map(plain));
});
