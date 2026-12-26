// 设置「给其他 AI 用」里「本地模型」那一组写什么（本地模型共享第 03 张）：开关下面那句、每个程序用过没有、每个模型前面写它是干什么的。
import { expect, test } from 'vitest';
import type { Sharing, SharingProgram } from '../../bridge';
import { accessText, modelLabel, NO_MODEL, portOf, switchDesc, usedText } from './sharing';

const base: Sharing = { on: true, address: 'http://127.0.0.1:17862/v1', programs: [], models: [], error: null, added: null };
const program = (lastUsed: string | null, requests = 0): SharingProgram => ({
  id: 'p', name: '记忆系统', added: '2026-01-01 08:00', lastUsed, today: { requests, texts: 0, seconds: 0 },
});

test('开关下面那句：关着说关了会怎样；端口被占说哪个端口；开着列能用的模型名，一个都没有时叫先去开', () => {
  expect(switchDesc({ ...base, on: false })).toBe('关闭时，其他程序无法使用本地模型');
  expect(switchDesc({ ...base, error: '端口 17862 被别的程序占着' })).toBe('端口 17862 已被其他程序占用，暂时无法连接');
  const two = [{ name: 'Qwen3-VL-Embedding-2B', kind: 'embedding' }, { name: 'Qwen3-ASR-1.7B-8bit', kind: 'transcription' }];
  expect(switchDesc({ ...base, models: two })).toBe('可用模型：Qwen3-VL-Embedding-2B、Qwen3-ASR-1.7B-8bit');
  expect(switchDesc(base)).toBe(NO_MODEL);
});

test('每个模型前面写它是干什么的，对方设置里哪一栏要什么就填哪个；以后多出来不认识的一类写「模型名」', () => {
  expect(modelLabel('embedding')).toBe('向量模型');
  expect(modelLabel('transcription')).toBe('语音识别模型');
  expect(modelLabel('speech')).toBe('模型名');
  // 防：一类名字碰上对象自带的属性，标签写成一段代码
  expect(modelLabel('toString')).toBe('模型名');
});

test('地址里的端口', () => {
  expect(portOf('http://127.0.0.1:17862/v1')).toBe('17862');
  expect(portOf('http://127.0.0.1:9/v1')).toBe('9');
});

test('程序那一行下面那句：今天用过的写几次、最近几点；昨天、更早、去年的写哪天几点（和备份「历史版本」一样，钟点不补零）；没用过写尚未使用', () => {
  const now = new Date(2026, 11, 4, 22, 0);
  expect(usedText(program('2026-12-04 21:50', 1280), now)).toBe('今天 1,280 次 · 最近 21:50');
  expect(usedText(program('2026-12-04 08:05', 3), now)).toBe('今天 3 次 · 最近 8:05');
  // 今天用过、过了零点后台把次数清零前：不写「今天 0 次」
  expect(usedText(program('2026-12-04 08:05'), now)).toBe('最近使用：今天 8:05');
  expect(usedText(program('2026-12-03 20:02'), now)).toBe('最近使用：昨天 20:02');
  expect(usedText(program('2026-11-28 10:00'), now)).toBe('最近使用：11月28日 10:00');
  expect(usedText(program('2025-12-31 23:59'), now)).toBe('最近使用：2025年12月31日 23:59');
  expect(usedText(program(null), now)).toBe('尚未使用');
  // 防：读不懂的时间当成没用过，不画成「NaN月NaN日」
  expect(usedText(program('昨天'), now)).toBe('尚未使用');
});

test('复制接入信息：一次给全接口地址、密钥、每个能用的模型（前面写是干什么的）；一个模型都没有时说去 himind 哪里开，不写「上方」', () => {
  const models = [{ name: 'Qwen3-VL-Embedding-2B', kind: 'embedding' }, { name: 'Qwen3-ASR-1.7B-8bit', kind: 'transcription' }];
  expect(accessText({ ...base, models }, 'hm-abc')).toBe(
    'himind 本地模型（用法与 OpenAI 接口相同）\n接口地址：http://127.0.0.1:17862/v1\n密钥：hm-abc\n'
      + '向量模型：Qwen3-VL-Embedding-2B\n语音识别模型：Qwen3-ASR-1.7B-8bit',
  );
  const none = accessText(base, 'hm-abc').split('\n');
  expect(none.at(-1)).toBe('模型：暂无可用的模型，请先在 himind 设置的「模型」中下载并开启');
  expect(none.join()).not.toContain('上方');
});
