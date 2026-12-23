// 设置「收集」里 iPhone 那一页（第 1 段第 25 张工单，施工地图「手机收集怎么拿到推文」）：iPhone 上点分享里的「存到 himind」，
// 快捷指令把链接记进提醒事项里的「himind」列表，Mac 上的 himind 收下（拿不到内容的标「待补全」，公众号的文章进收件箱那一页）、从列表里删掉。
// 「从 iPhone 收」打开以后后台看着这个列表（第一次读提醒事项系统会弹窗问）；开着这一页时隔一会儿问一次现在怎样。
// 二维码照快捷指令的 iCloud 链接画（后台画好给过来），扫一下就能添加；还没有链接时写清楚暂时扫不了。
import { useState } from 'react';
import type { WindowShell } from '../../bridge';
import { Button, Switch } from '../../parts';
import { Group, Row } from './Group';
import { codeHint, inboxLine, type InboxLine } from './phoneState';
import { useRemote, valueOf } from './useRemote';

/** 开着这一页时隔多久问一次（刚打开、刚允许读提醒事项时要很快变过来） */
const POLL = 3000;

export function PhoneGroups({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const { remote, set } = useRemote('收件箱', () => shell.phone.inbox(), { online, every: POLL });
  const inbox = valueOf(remote);
  // 点了、还没存上时先照点的画
  const [draft, setDraft] = useState<boolean | null>(null);
  const [problem, setProblem] = useState<string | null>(null);
  const on = draft ?? inbox?.on ?? false;

  const flip = async (next: boolean) => {
    setDraft(next);
    setProblem(null);
    const result = await shell.phone.turn(next);
    setDraft(null);
    if (result.ok) set(result.value);
    else setProblem(result.reason === 'offline' ? '无法连接后台，未能保存' : `保存失败：${result.message}`);
  };

  const line: InboxLine =
    online === false
      ? { text: '无法连接后台，无法显示接收状态' }
      : problem
        ? { text: problem, tone: 'error' }
        : draft !== null
          ? { text: draft ? '正在开启' : '正在关闭' }
          : inbox
            ? inboxLine(inbox, new Date())
            : remote.state === 'error'
              ? { text: `无法读取：${remote.message}`, tone: 'error' }
              : { text: '正在读取' };
  return (
    <>
      <Group
        title="iPhone 快捷指令"
        note="在分享菜单中选择「存到 himind」，链接经提醒事项的「himind」列表同步到 Mac，himind 接收后自动从列表中删除；Mac 关机期间也不会丢失。"
        data-group="快捷指令"
      >
        <Row label="从 iPhone 接收" desc={<span data-tone={line.tone}>{line.text}</span>} data-row="从 iPhone 收">
          <Switch checked={on} label="从 iPhone 接收" disabled={!inbox || online === false || draft !== null} onChange={(next) => void flip(next)} />
        </Row>
        {line.privacy && (
          <Row label="允许 himind 读取提醒事项" desc="开启后返回此处，几秒后自动连接" data-row="权限">
            <Button size="sm" onClick={() => shell.phone.openPrivacy()}>
              打开系统设置
            </Button>
          </Row>
        )}
      </Group>
      <Group title="添加快捷指令" note="每台 iPhone 只需添加一次。" data-group="添加快捷指令">
        {inbox?.qr && inbox.state === 'watching' ? (
          <div className="set-qr" data-row="二维码">
            <img className="set-qr-code" src={inbox.qr} alt="「存到 himind」快捷指令的二维码" />
            <ol className="set-steps">
              <li>用 iPhone 相机扫描左侧的二维码</li>
              <li>点「添加快捷指令」</li>
              <li>在 X 中看到想保存的推文时，点分享，再选择「存到 himind」</li>
            </ol>
          </div>
        ) : (
          <Row label="扫码添加" desc={inbox ? codeHint(inbox) : '正在读取'} data-row="二维码" />
        )}
      </Group>
    </>
  );
}
