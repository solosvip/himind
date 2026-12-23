// 模型那一组每行的「测试」（第 1 段第 22 张；本机 AI 工具第 03 张也用）：悬停这一行才出现（本机 AI 工具那一组一直在：那一组就是看接没接通的）；
// 点了原地转圈，通了写多快、过一会儿回到「测试」，
// 不通的原因由这一行写在名字下面（failed），直到再测、改了它。网上模型照填的问，本机 AI 工具只给编号。
import { useState } from 'react';
import type { AITested, AITrial, WindowShell } from '../../bridge';
import { Button } from '../../parts';

/** 测试的样子：没点、在问、通了（过一会儿回到「测试」）、不通 */
type Trying = { state: 'idle' } | { state: 'busy' } | { state: 'done'; tested: AITested };

/** 通了的那句留多久 */
const SHOW_OK = 2200;

export function useModelTest(shell: WindowShell, trial: AITrial) {
  const [trying, setTrying] = useState<Trying>({ state: 'idle' });
  const test = async () => {
    setTrying({ state: 'busy' });
    const result = await shell.ai.test(trial);
    const tested: AITested = result.ok ? result.value : { ok: false, seconds: 0, message: result.reason === 'offline' ? '无法连接后台，未能测试' : result.message };
    setTrying({ state: 'done', tested });
    if (tested.ok) setTimeout(() => setTrying((now) => (now.state === 'done' && now.tested === tested ? { state: 'idle' } : now)), SHOW_OK);
  };
  const failed = trying.state === 'done' && !trying.tested.ok ? trying.tested.message : null;
  const passed = trying.state === 'done' && trying.tested.ok ? trying.tested : null;
  return { trying, test, failed, passed, tested: trying.state === 'done' ? (passed ? 'ok' : 'failed') : undefined };
}

export function TestButton({ check, disabled, always = false }: { check: ReturnType<typeof useModelTest>; disabled: boolean; always?: boolean }) {
  const { trying, passed } = check;
  return (
    <Button
      size="sm"
      className="set-test"
      icon={passed ? 'check' : undefined}
      busy={trying.state === 'busy'}
      data-shown={always || trying.state !== 'idle' || undefined}
      data-ok={passed ? '' : undefined}
      disabled={disabled}
      onClick={() => void check.test()}
    >
      {passed ? `连接正常 · ${passed.seconds.toFixed(1)} 秒` : '测试'}
    </Button>
  );
}
