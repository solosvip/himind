// 头一回登上 ChatGPT 时弹的说明（本机 AI 工具第 05、11 张；照 OpenAI 的 UI/UX 建议，只弹一回）：用的是你订阅里的额度、himind 不另收费。
// 照「了解更多」那种靠左的窄框，不放图标（待定第 35 张）；只有「知道了」（↩）——用量用户自己去 ChatGPT 里管，不带「管理用量」（2026-12-05 用户定）。
import { useState } from 'react';
import { Button, Sheet } from '../../parts';
import './chatgpt.css';

export function ChatGPTWelcome({ open, email, onClose }: { open: boolean; email: string | null; onClose(): void }) {
  // 关上的那一下里面的字不变
  const [last, setLast] = useState(email);
  if (open && email !== last) setLast(email);
  return (
    <Sheet
      open={open}
      onClose={onClose}
      title="正在使用你的 ChatGPT 订阅"
      width="narrow"
      foot={
        <>
          <span className="sheet-gap" />
          <Button variant="primary" onClick={onClose}>
            知道了
          </Button>
        </>
      }
    >
      <p className="chatgpt-welcome">
        {last ? `已登录 ${last}。` : ''}
        {'分给 ChatGPT 的功能会使用你 ChatGPT 订阅中的额度，himind 不另外收费。'}
      </p>
    </Sheet>
  );
}
