// 设置「模型」的「本机 AI 工具」一组（本机 AI 工具第 03、07、10 张）：这台 Mac 上装好并登录的 AI 命令行工具，himind 自己找到，
// 用你已有的订阅，不用填地址和密钥；和「接口模型」分开两组（2026-12-04 用户定：怎么来、怎么加、怎么管不一样的不混排）。
// - 一个工具一行，左边状态标记：能用的绿勾，用不了的、找不到了的黄点，后面写原因和怎么办。
// - 这一组只看接没接通、能不能用（2026-12-04 用户定）：能用的右边一直有「测试」，用它自己的默认模型问一句；用哪个模型在功能分配里跟着功能选。
//   随装随卸，不能删。
// - 最后一行说怎么加：在终端里装好、登录，点「重新查找」（找得更深）；一个都没找到时能把找过哪里复制出来。
// - 最前面是 ChatGPT（account，ChatGPTRow 给的；本机 AI 工具第 05、11 张）：不用装，在这里登录，一直在（2026-12-04 用户定放进这一组）。
import type { ReactNode } from 'react';
import type { AILocalTool, AIModels, WindowShell } from '../../bridge';
import { Button, showToast, StatusMark } from '../../parts';
import { Group } from './Group';
import { localDesc, SEARCHING, SUPPORTED } from './localTools';
import { TestButton, useModelTest } from './ModelTest';

// 写成一行放得下（和原来那句一样长）
const NOTE = '使用你已有的 AI 订阅，不用填写接口地址和密钥。ChatGPT 在这里登录，装好并登录的命令行工具会自动找到。';

export function LocalToolsGroup({ ai, account, shell, disabled, onFind }: {
  ai: AIModels | undefined;
  /** 排在最前面的 ChatGPT 那一行 */
  account: ReactNode;
  shell: WindowShell;
  disabled: boolean;
  onFind(): void;
}) {
  return (
    <Group title="本机 AI 工具" note={NOTE} data-group="本机 AI 工具">
      {account}
      {ai?.local.map((tool) => (
        <ToolRow key={`${tool.id} ${tool.state}`} ai={ai} tool={tool} shell={shell} disabled={disabled} />
      ))}
      <FindRow ai={ai} shell={shell} disabled={disabled} onFind={onFind} />
    </Group>
  );
}

function ToolRow({ ai, tool, shell, disabled }: { ai: AIModels; tool: AILocalTool; shell: WindowShell; disabled: boolean }) {
  const check = useModelTest(shell, { url: '', model: '', id: tool.id });
  const ready = tool.state === 'ready';
  return (
    <div className="set-row" data-two="" data-local={tool.id} data-tested={check.tested}>
      <StatusMark state={ready ? 'done' : 'attention'} />
      <div className="set-text">
        <div className="set-label">{tool.name}</div>
        <div className="set-desc" data-tone={check.failed ? 'error' : undefined}>
          {check.failed ? `连接失败：${check.failed}` : localDesc(ai, tool)}
        </div>
      </div>
      {ready && (
        <div className="set-end">
          <TestButton check={check} disabled={disabled} always />
        </div>
      )}
    </div>
  );
}

/** 最后一行：怎么加进来；在找时写正在查找，一个都没找到时写没找到、能复制找过哪里 */
function FindRow({ ai, shell, disabled, onFind }: { ai: AIModels | undefined; shell: WindowShell; disabled: boolean; onFind(): void }) {
  const searching = ai?.searching === true;
  const none = ai !== undefined && ai.local.length === 0 && !searching;
  const copyLooked = () => {
    if (!ai) return;
    shell.copyText(ai.looked.join('\n'));
    showToast('已复制查找记录', { icon: 'copy' });
  };
  return (
    <div className="set-row" data-two="" data-row="重新查找">
      <div className="set-text">
        <div className="set-label">{searching ? SEARCHING : none ? '没有找到本机的 AI 工具' : '没看到你装的工具？'}</div>
        <div className="set-desc">在终端里装好并登录后，点「重新查找」。目前支持 {SUPPORTED}</div>
      </div>
      <div className="set-end">
        {none && ai.looked.length > 0 && (
          <Button size="sm" disabled={disabled} onClick={copyLooked}>
            复制查找记录
          </Button>
        )}
        <Button size="sm" busy={searching} disabled={disabled || ai === undefined} onClick={onFind}>
          重新查找
        </Button>
      </div>
    </div>
  );
}
