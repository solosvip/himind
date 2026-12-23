// 设置「收集」里的 Telegram 机器人（第 1 段第 26 张工单，施工地图「手机收集怎么拿到推文」）：在 X 里点分享、选 Telegram 发给自己的机器人，就存进 himind。
// 没连上时一步步带着做：① 打开 BotFather 建机器人 ② 把它给的口令贴进来 ③ 给机器人发一句话（谁先发 himind 就只认谁）；
// 做到哪一步，那一步亮着、做完的打勾（打勾那一下跳一跳），不用读完说明才知道该干什么。认下账号以后几步收起来，只留现在怎样、换一个账号、断开。
// 口令只往后台送（后台存进钥匙串、从不回给网页），输入框连上以后清空。开着这一页时隔一会儿问一次现在怎样：用户在手机上发了第一句话，这里自己变过来。
import { useEffect, useRef, useState, type FormEvent, type ReactNode } from 'react';
import { BOT_FATHER, botLink, type WindowShell } from '../../bridge';
import { askConfirm, Button, celebrate, showToast, TextInput } from '../../parts';
import { Icon } from '../../icons';
import { Group, Row } from './Group';
import { botLine, botSteps, type StepState } from './telegramState';
import { isPast, useRemote, valueOf } from './useRemote';

/** 开着这一页时隔多久问一次（手机上发了第一句话，这里要很快变过来） */
const POLL = 3000;

export function TelegramGroup({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const { remote, set } = useRemote('Telegram', () => shell.phone.bot(), { online, every: POLL });
  const bot = valueOf(remote);
  const [token, setToken] = useState('');
  const [busy, setBusy] = useState(false);
  const [problem, setProblem] = useState<string | null>(null);
  const before = useRef<NonNullable<typeof bot>['state'] | undefined>(undefined);
  useEffect(() => {
    if (isPast(remote)) return;
    if (before.current === 'waiting' && bot?.state === 'bound') showToast(`已绑定 ${bot.user ?? ''}，今后只接收此账号发送的内容`, { icon: 'check' });
    before.current = bot?.state;
  }, [bot?.state, bot?.user, remote]);

  const connect = async (event: FormEvent) => {
    event.preventDefault();
    if (!token.trim() || busy) return;
    setBusy(true);
    setProblem(null);
    const result = await shell.phone.connect(token);
    setBusy(false);
    if (!result.ok) return setProblem(result.reason === 'offline' ? '无法连接后台，未能连接' : result.message);
    setToken('');
    set(result.value);
  };
  const rebind = async () => {
    const result = await shell.phone.rebind();
    if (!result.ok) return showToast(`更换失败：${result.message}`, { icon: 'alert' });
    set(result.value);
    showToast(`给 @${result.value.bot ?? '机器人'} 发送一条消息，即可绑定该账号`);
  };
  const disconnect = async () => {
    const yes = await askConfirm({
      title: `断开 @${bot?.bot ?? '机器人'}？`,
      detail: 'himind 将不再接收它的消息，口令从钥匙串中删除；机器人仍保留在 Telegram 中，重新填入口令即可再次连接。',
      confirmLabel: '断开连接',
    });
    if (!yes) return;
    const result = await shell.phone.disconnect();
    if (!result.ok) return showToast(`断开失败：${result.message}`, { icon: 'alert' });
    set(result.value);
  };

  const line = online === false ? { text: '无法连接后台，无法显示机器人状态' } : bot ? botLine(bot, new Date()) : { text: remote.state === 'error' ? `无法读取：${remote.message}` : '正在读取' };
  const steps = bot ? botSteps(bot) : null;
  const off = online === false || !bot;
  return (
    <Group
      title="Telegram 机器人"
      note="在 X 中点分享，选择 Telegram 发送给你自己的机器人，即可存入 himind。在中国大陆需开启代理；Mac 关机超过 24 小时，期间发送的内容会丢失。"
      data-group="Telegram"
    >
      <Row label={bot?.bot ? `@${bot.bot}` : '未连接'} desc={<span data-tone={line.tone}>{line.text}</span>} data-row="机器人">
        {bot && bot.state !== 'off' && (
          <Button size="sm" disabled={off} onClick={() => void disconnect()}>
            断开
          </Button>
        )}
      </Row>
      {bot && bot.state !== 'off' && bot.user && (
        <Row label={`仅接收 ${bot.user}`} desc="其他账号发给机器人的消息将被忽略" data-row="账号">
          <Button size="sm" disabled={off} onClick={() => void rebind()}>
            更换账号
          </Button>
        </Row>
      )}
      {steps && (
        <ol className="set-tg" aria-label="连接 Telegram 机器人的三个步骤">
          <Step n={1} state={steps[0]} title="在 Telegram 中创建机器人" desc="打开 BotFather，发送 /newbot，按提示为机器人命名">
            <Button size="sm" disabled={off} onClick={() => shell.openLink(BOT_FATHER)}>
              打开 BotFather
            </Button>
          </Step>
          <Step n={2} state={steps[1]} title="将口令粘贴到此处" desc="BotFather 最后回复的长字符串：一串数字、一个冒号，再加一长串字母">
            <form className="set-tg-form" onSubmit={(event) => void connect(event)}>
              <TextInput
                type="password"
                value={token}
                autoComplete="off"
                spellCheck={false}
                aria-label="机器人的口令"
                placeholder="123456789:AAExampleToken"
                invalid={!!problem}
                disabled={off || busy}
                onChange={(event) => {
                  setToken(event.target.value);
                  setProblem(null);
                }}
              />
              <Button size="sm" type="submit" busy={busy} disabled={off || !token.trim()}>
                连接
              </Button>
            </form>
            {problem && (
              <p className="set-tg-problem" data-tone="error" role="alert">
                {problem}
              </p>
            )}
          </Step>
          <Step n={3} state={steps[2]} title={bot?.bot ? `给 @${bot.bot} 发送一条消息` : '给机器人发送一条消息'} desc="himind 只接收第一个发送消息的账号，其他人发送的消息将被忽略">
            <Button size="sm" disabled={off || !bot?.bot || steps[2] === 'later'} onClick={() => bot?.bot && shell.openLink(botLink(bot.bot))}>
              {bot?.bot ? `打开 @${bot.bot}` : '打开机器人'}
            </Button>
          </Step>
        </ol>
      )}
    </Group>
  );
}

/** 一步：左边一个圆（第几步，做完了换成勾，打勾那一下跳一跳），右边要做什么和这一步的按钮 */
function Step({ n, state, title, desc, children }: { n: number; state: StepState; title: string; desc: string; children: ReactNode }) {
  const mark = useRef<HTMLSpanElement>(null);
  const was = useRef(state);
  useEffect(() => {
    if (was.current !== 'done' && state === 'done') celebrate(mark.current);
    was.current = state;
  }, [state]);
  return (
    <li className="set-tg-step" data-state={state} aria-current={state === 'now' ? 'step' : undefined}>
      <span ref={mark} className="set-tg-mark" role="img" aria-label={state === 'done' ? `第 ${n} 步，已完成` : `第 ${n} 步`}>
        {state === 'done' ? <Icon name="check" size="sm" /> : n}
      </span>
      <div className="set-tg-body">
        <div className="set-tg-t">{title}</div>
        <div className="set-tg-d">{desc}</div>
        {state !== 'done' && <div className="set-tg-act">{children}</div>}
      </div>
    </li>
  );
}
