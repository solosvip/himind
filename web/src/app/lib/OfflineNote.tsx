// 后台没开时列表上面那一行（第 1 段第 05 张）：列表先停在这里，后台起来后自己接上。
// 后台要用户在系统设置的「登录项」里允许才能跑时（待定 07：外框登记开机启动，系统说要允许），改说去哪里允许，带一个按钮打开那一页；
// 允许了外框下一回就连上，这一行自己消失。要不要允许是外框说的（agent 消息的 approval）；外框把最近一回说的在订上时先说一遍，这一行晚画出来也知道。
// 后台卡住不回话、外框正在叫它重来时（待定 33，agent 消息的 restarting），改说正在重新启动；起来了这一行自己消失，列表重取。
import { useEffect, useState } from 'react';
import type { Shell } from '../../bridge';
import { Icon } from '../../icons';
import { Button } from '../../parts';
import './offlineNote.css';

/** icon：前面带个图标（提示词那一页，和它自己的提示一个样子） */
export function OfflineNote({ shell, icon = false }: { shell: Pick<Shell, 'subscribe' | 'openLoginItems'>; icon?: boolean }) {
  const [approval, setApproval] = useState(false);
  const [restarting, setRestarting] = useState(false);
  useEffect(
    () =>
      shell.subscribe((event) => {
        if (event.type !== 'agent') return;
        setApproval(event.approval === true);
        setRestarting(event.restarting === true);
      }),
    [shell],
  );
  const mark = icon && <Icon name="alert" size="md" />;
  if (restarting)
    return (
      <p className="app-offline" role="status" data-restarting="">
        {mark}后台没有响应，正在重新启动
      </p>
    );
  if (!approval)
    return (
      <p className="app-offline" role="status">
        {mark}无法连接后台，列表暂停更新；后台恢复后会自动重新连接。
      </p>
    );
  return (
    <div className="app-offline" role="status" data-approval="">
      {mark}
      <span>需要允许 himind 在后台运行：请在「系统设置 › 通用 › 登录项与扩展」中打开 himind，打开后将自动连接。</span>
      <Button size="sm" onClick={() => shell.openLoginItems()}>
        打开登录项设置
      </Button>
    </div>
  );
}
