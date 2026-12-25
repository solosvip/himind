// 设置「收集」里的 GitHub 星标那一页（GitHub这条线第 07 张，docs/adr/0023）：填一次用户名 → 先数点过几个、已经有几个 → 选剩下的收不收 → 以后新点的自己收进来。
// 走到哪一步只出那一步要你做的：没填时只有一个框；数完了出两颗按钮；跟着时是开关、现在查看、移除。
// 下面一组只读密钥，主页设成私密的才用得上；密钥只往后台送（存进钥匙串、从不回给网页），框填上以后清空。开着这一页时隔一会儿问一次。
// 填过用户名的，再下面是同步记录（StarLogGroup，第 17 张）。
// 正在从 HiGitHub 导入、说明书还没下完时，最下面多一组写到哪了（HiGitHubGroup，第 06 张；平常在「高级」里）。
import { useState, type FormEvent, type ReactNode } from 'react';
import { GITHUB_PROFILE_SETTINGS, NEW_STARS_KEY, type GitHubStars, type WindowShell } from '../../bridge';
import { askConfirm, Button, showToast, Switch, TextInput, useNow } from '../../parts';
import { restOf, starsLine } from '../../projects';
import { countText } from '../../shared';
import { Group, Row } from './Group';
import { HiGitHubGroup } from './HiGitHubGroup';
import { StarLogGroup } from './StarLogGroup';
import { useRemote, valueOf } from './useRemote';

const POLL = 3000;
type Ask = () => ReturnType<WindowShell['stars']['read']>;

export function GitHubStarsGroup({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const { remote, set } = useRemote('GitHub 星标', () => shell.stars.read(), { online, every: POLL });
  const now = useNow(POLL);
  /** 正在等哪一颗按钮的回话 */
  const [busy, setBusy] = useState<string | null>(null);
  const stars = valueOf(remote);
  const off = online === false || !stars || busy !== null;

  /** 回 null 是成了，回一句是为什么没成 */
  const tell = async (name: string, ask: Ask): Promise<string | null> => {
    setBusy(name);
    const result = await ask();
    setBusy(null);
    if (!result.ok) return result.reason === 'offline' ? '无法连接后台，请稍后重试' : result.message;
    set(result.value);
    return null;
  };
  const press = async (name: string, ask: Ask) => {
    const problem = await tell(name, ask);
    if (problem) showToast(problem, { icon: 'alert' });
  };
  const remove = async (user: string) => {
    const yes = await askConfirm({
      title: `移除 ${user}？`,
      detail: 'himind 将不再查看它的星标，填写的密钥一并删除；已保存的项目仍会保留。',
      confirmLabel: '移除',
    });
    if (yes) await press('移除', () => shell.stars.remove());
  };

  const line = online === false ? { text: '无法连接后台，无法显示星标状态' }
    : stars ? starsLine(stars, now)
      : { text: remote.state === 'error' ? `无法读取：${remote.message}` : '正在读取' };
  const desc = <span data-tone={line.tone}>{line.text}</span>;
  const user = stars?.user;
  const following = stars?.stage === 'following';
  return (
    <>
      <Group
        title="GitHub 星标"
        note="在 GitHub 上点了星标的项目，himind 会在十几分钟内自动保存；Mac 睡眠期间点的，唤醒后补上。只读取公开的星标列表，不需要登录。"
        data-group="GitHub 星标"
      >
        {!user ? (
          <FillRow name="用户名" label="GitHub 用户名" desc={line.text} placeholder="用户名或主页地址" button="开始统计" off={off} busy={busy === '用户名'}
            onSend={(typed) => tell('用户名', () => shell.stars.follow(typed))} />
        ) : (
          <Row label={user} desc={desc} data-row="状态">
            {stars.trouble === 'hidden' && (
              <Button size="sm" disabled={off} onClick={() => shell.openLink(GITHUB_PROFILE_SETTINGS)}>
                打开 GitHub 设置
              </Button>
            )}
            {stars.on && stars.stage !== 'choosing' && (
              <Button size="sm" disabled={off || stars.looking} busy={stars.looking || busy === '查看'}
                onClick={() => void press('查看', () => shell.stars.look())}>
                立即查看
              </Button>
            )}
          </Row>
        )}
        {user && stars.trouble === 'no_user' && (
          <FillRow name="用户名" label="新的用户名" desc="填写后重新统计，已保存的项目不会重复保存" placeholder="用户名或主页地址" button="开始统计" off={off}
            busy={busy === '用户名'} onSend={(typed) => tell('用户名', () => shell.stars.follow(typed))} />
        )}
        {stars && <Choice stars={stars} off={off} busy={busy} onChoose={(name, all) => void press(name, () => shell.stars.start(all))} />}
        {following && (
          <Row label="自动保存新点的星标" desc="每 15 分钟查看一次。在 GitHub 上取消星标的项目会移到「归档」，内容保留，重新标星后恢复" data-row="开关">
            <Switch checked={stars.on} label="自动保存新点的星标" disabled={off} onChange={(on) => void press('开关', () => shell.stars.turn(on))} />
          </Row>
        )}
        {user && (
          <Row label="移除此用户名" desc="不再查看它的星标，已保存的项目仍会保留" data-row="移除">
            <Button size="sm" disabled={off} onClick={() => void remove(user)}>
              移除
            </Button>
          </Row>
        )}
      </Group>
      {user && (
        <Group title="只读密钥" note="主页设为私密时，凭只读密钥才能看到你的星标；公开的主页不需要。密钥只能查看星标，储存在本机钥匙串中。" data-group="只读密钥">
          {stars.hasKey && stars.trouble !== 'bad_key' ? (
            <Row label="已填写" desc="储存在本机钥匙串中" data-row="密钥">
              <Button size="sm" disabled={off} busy={busy === '密钥'} onClick={() => void press('密钥', () => shell.stars.setKey(''))}>
                删除
              </Button>
            </Row>
          ) : (
            <FillRow name="密钥" label={stars.hasKey ? '重新填写' : '未填写'} desc="主页设为私密时才需要。在 GitHub 上创建时，名称和权限已填好" secret
              placeholder="github_pat_" button="保存" off={off} busy={busy === '密钥'} onSend={(typed) => tell('密钥', () => shell.stars.setKey(typed))}>
              <Button size="sm" disabled={off} onClick={() => shell.openLink(NEW_STARS_KEY)}>
                在 GitHub 上创建
              </Button>
            </FillRow>
          )}
        </Group>
      )}
      {user && <StarLogGroup shell={shell} online={online} />}
      <HiGitHubGroup shell={shell} online={online} onlyActive />
    </>
  );
}

/** 剩下的收不收：数完了问一回；选过只收以后的，留一颗「全部保存」，改主意时用 */
function Choice({ stars, off, busy, onChoose }: { stars: GitHubStars; off: boolean; busy: string | null; onChoose(name: string, all: boolean): void }) {
  if (stars.stage === 'choosing') {
    return (
      <Row label={`其余 ${countText(restOf(stars), ' ')} 个项目`} desc="逐个保存，数量多时需要较长时间，可以离开此页" data-row="其余">
        <Button size="sm" disabled={off} busy={busy === '以后'} onClick={() => onChoose('以后', false)}>
          仅保存以后新点的
        </Button>
        <Button size="sm" variant="primary" disabled={off} busy={busy === '全部'} onClick={() => onChoose('全部', true)}>
          全部保存
        </Button>
      </Row>
    );
  }
  if (stars.stage !== 'following' || !stars.skipped) return null;
  return (
    <Row label={`以前点过的 ${countText(stars.skipped, ' ')} 个未保存`} desc="当时选择了仅保存以后新点的" data-row="其余">
      <Button size="sm" disabled={off} busy={busy === '全部'} onClick={() => onChoose('全部', true)}>
        全部保存
      </Button>
    </Row>
  );
}

/** 要填一样东西的一行：上面照常是名字、说明和右边的按钮，下面一行一个框、一颗按钮；没成时说明那一行换成红字写为什么，框里的留着 */
function FillRow({ name, label, desc, placeholder, button, secret = false, off, busy, onSend, children }: {
  name: string;
  label: string;
  desc: string;
  placeholder: string;
  button: string;
  secret?: boolean;
  off: boolean;
  busy: boolean;
  onSend(typed: string): Promise<string | null>;
  children?: ReactNode;
}) {
  const [typed, setTyped] = useState('');
  const [problem, setProblem] = useState<string | null>(null);
  const send = async (event: FormEvent) => {
    event.preventDefault();
    if (!typed.trim() || off) return;
    setProblem(null);
    const why = await onSend(typed);
    setProblem(why);
    if (!why) setTyped('');
  };
  return (
    <form className="set-fill" data-row={name} onSubmit={(event) => void send(event)}>
      <Row label={label} desc={problem ? <span data-tone="error" role="alert">{problem}</span> : desc}>
        {children}
      </Row>
      <div className="set-fill-in">
        <TextInput
          type={secret ? 'password' : 'text'}
          value={typed}
          autoComplete="off"
          spellCheck={false}
          aria-label={secret ? '只读密钥' : label}
          placeholder={placeholder}
          invalid={!!problem}
          disabled={off}
          onChange={(event) => {
            setTyped(event.target.value);
            setProblem(null);
          }}
        />
        <Button type="submit" busy={busy} disabled={off || !typed.trim()}>
          {button}
        </Button>
      </div>
    </form>
  );
}
