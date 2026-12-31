// 模型一行写平台叫什么（第 1 段第 22 张工单，照新原型 设置.js 的 provider）：「OpenRouter · 用在 1 项功能」。
// 模型代号和接口地址是配置，收在编辑窗口里；认不出来的写接口地址的域名。本机运行的服务（Freetoken 这类）写「本机服务」，和「本机 AI 工具」那一组分开（本机 AI 工具第 10 张）。
const PROVIDERS: readonly [RegExp, string][] = [
  [/openrouter/i, 'OpenRouter'],
  [/anthropic/i, 'Anthropic'],
  [/openai\.com/i, 'OpenAI'],
  [/googleapis|generativelanguage/i, 'Google'],
  [/deepseek/i, 'DeepSeek'],
  [/moonshot|kimi/i, 'Kimi'],
  [/\.maas\.aliyuncs\.com/i, '阿里云百炼'],
  [/dashscope|aliyuncs/i, '通义千问'],
  [/typesafe\.ai/i, 'TypeSafe'],
  [/bigmodel|zhipu/i, '智谱'],
  [/volces|volcengine|ark\./i, '火山方舟'],
  [/siliconflow/i, '硅基流动'],
  [/voyageai/i, 'Voyage AI'],
  [/jina\.ai/i, 'Jina'],
  [/\/\/(127\.0\.0\.1|localhost|\[::1\])([:/]|$)/i, '本机服务'],
];

export function providerOf(url: string): string {
  const known = PROVIDERS.find(([pattern]) => pattern.test(url));
  if (known) return known[1];
  try {
    return new URL(url).hostname || '自定义接口';
  } catch {
    return '自定义接口';
  }
}
