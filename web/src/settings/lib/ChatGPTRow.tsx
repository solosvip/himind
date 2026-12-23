// 设置「模型」的「本机 AI 工具」一组里 ChatGPT 那一行（本机 AI 工具第 05、11 张）：登录你已有的 ChatGPT 订阅，用订阅里的额度。
// 排在这一组最前面（2026-12-04 用户定放进本机 AI 工具：都是用自己已有的订阅、不填地址和密钥）；它不用装程序，在浏览器里登录，
// himind 自己记着这份登录，所以一直在、不随「重新查找」来去。
// 那一行左边的状态标记：没登录灰点、在等浏览器那边蓝点呼吸、能用绿勾、要重新登录黄点。右边：
// - 没登录、要重新登录：黑底白字带标识的「使用 ChatGPT 登录」（OpenAI 规定的样子）；
// - 在等浏览器：「重新打开登录页」「取消」；
// - 能用：和 Claude Code 那几行一样只有「测试」（这一组也是看接没接通的）；测出额度用完了只在下面说额度，不带按钮。
//   2026-12-05 用户定：不要「管理用量」（开 ChatGPT 套餐不是只为 himind，用量用户自己去 ChatGPT 里管），也不要「退出登录」和「更多」。
import { CHATGPT_ID, type AIModels, type WindowShell } from '../../bridge';
import { Button, StatusMark, type MarkState } from '../../parts';
import { chatgptDesc, chatgptFailed, chatgptLook, CHATGPT_NAME, type ChatGPTLook } from './chatgpt';
import './chatgpt.css';
import { TestButton, useModelTest } from './ModelTest';
import type { ChatGPTLogin } from './useChatGPT';

const MARK: Record<ChatGPTLook, MarkState> = { out: 'idle', waiting: 'busy', ready: 'done', planOff: 'attention', problem: 'attention' };

/** 还在读登录状态时先不出这一行（和本机工具一样读到了才出）；读不出来写原因 */
export function ChatGPTRow({ ai, login, shell, disabled }: { ai: AIModels | undefined; login: ChatGPTLogin; shell: WindowShell; disabled: boolean }) {
  const { state } = login;
  if (state) return <LoginRow key={chatgptLook(state)} ai={ai} login={login} shell={shell} disabled={disabled} />;
  if (!login.failed) return null;
  return (
    <div className="set-row" data-two="" data-account={CHATGPT_ID}>
      <StatusMark state="attention" />
      <div className="set-text">
        <div className="set-label">{CHATGPT_NAME}</div>
        <div className="set-desc" data-tone="error">{`无法读取登录状态：${login.failed}`}</div>
      </div>
    </div>
  );
}

function LoginRow({ ai, login, shell, disabled }: { ai: AIModels | undefined; login: ChatGPTLogin; shell: WindowShell; disabled: boolean }) {
  const check = useModelTest(shell, { url: '', model: '', id: CHATGPT_ID });
  const state = login.state!;
  const look = chatgptLook(state);
  return (
    <div className="set-row" data-two="" data-account={CHATGPT_ID} data-look={look} data-tested={check.tested}>
      <StatusMark state={MARK[look]} />
      <div className="set-text">
        <div className="set-label">{CHATGPT_NAME}</div>
        <div className="set-desc" data-tone={check.failed || look === 'problem' ? 'error' : undefined}>
          {check.failed ? chatgptFailed(check.failed) : chatgptDesc(ai, state)}
        </div>
      </div>
      <div className="set-end">
        {look === 'waiting' ? (
          <>
            <Button size="sm" disabled={disabled} onClick={login.reopen}>
              {login.url ? '重新打开登录页' : '重新登录'}
            </Button>
            <Button size="sm" disabled={disabled} onClick={() => void login.cancel()}>
              取消
            </Button>
          </>
        ) : look === 'ready' ? (
          <TestButton check={check} disabled={disabled} always />
        ) : (
          <Button size="sm" variant="primary" icon="chatgpt" className="chatgpt-btn" disabled={disabled} onClick={() => void login.signIn()}>
            使用 ChatGPT 登录
          </Button>
        )}
      </div>
    </div>
  );
}
