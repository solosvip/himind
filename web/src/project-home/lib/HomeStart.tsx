// 第一次打开 GitHub（GitHub这条线第 19 张，照 HiGitHub 的 first-run、empty-home）：一个项目都没有时，在首页上填用户名、选收哪些、看着一个个收进来，
// 走到哪一步都在这一块里换，不用去设置。底是一片星，收了几成亮几成。收着的时候，下面两行说清还缺什么：写介绍的模型、图片生成模型，
// 当场选完还在这里。以前在设置里开始的、中途关掉再打开的，从那一步接着。
import { useEffect, useState, type FormEvent, type ReactNode } from 'react';
import type { AIFeature, AIModels, GitHubStars, HomeFacts, WindowShell } from '../../bridge';
import { Icon, type IconName } from '../../icons';
import { Button, showToast, TextInput } from '../../parts';
import { restOf, StarSky, troubleText } from '../../projects';
import { countText, nextTimeText } from '../../shared';
import { litOf, type Start } from './start';
import type { StartHandle } from './useStart';
import { useCountUp } from './useCountUp';
import './homeStart.css';

/** 当场选模型：挨着哪颗按钮、给哪样功能、选好了做什么 */
export type PickModelFor = (feature: AIFeature, at: HTMLElement, onPicked?: () => void) => void;

export interface HomeStartProps {
  shell: WindowShell;
  start: Start;
  handle: StartHandle;
  facts: ReadonlyMap<number, HomeFacts>;
  now: Date;
  onPickModel: PickModelFor;
  /** 到设置「GitHub 星标」 */
  onStars(): void;
}

export function HomeStart({ shell, start, handle, facts, now, onPickModel, onStars }: HomeStartProps) {
  const { stars, busy } = handle;
  const { step } = start;
  const collecting = step === 'running' || step === 'paused' || step === 'done';
  return (
    <section className="home-start" data-step={step} aria-label="收藏 GitHub 星标">
      <div className="home-start-face">
        <StarSky className="home-start-sky" lit={litOf(start, stars?.counted ?? null)} />
        <div className="home-start-words" key={collecting ? 'collecting' : step}>
          {step === 'ask' ? <Ask shell={shell} handle={handle} /> : stars && <Words {...{ shell, start, handle, stars, now, onStars }} busy={busy} />}
        </div>
      </div>
      {collecting && <Needs shell={shell} facts={facts} onPickModel={onPickModel} />}
    </section>
  );
}

function Ask({ shell, handle }: { shell: WindowShell; handle: StartHandle }) {
  const [typed, setTyped] = useState('');
  const [problem, setProblem] = useState<string | null>(null);
  const waiting = handle.busy === '用户名';
  const send = async (event: FormEvent) => {
    event.preventDefault();
    if (!typed.trim() || waiting) return;
    setProblem(null);
    setProblem(await handle.tell('用户名', () => shell.stars.follow(typed)));
  };
  return (
    <>
      <h2>收藏标过星的 GitHub 项目</h2>
      <p>填写 GitHub 用户名后，标过星的项目可以全部存到本机，之后标星的自动收藏。只读取公开的星标列表，不需要登录。</p>
      <form className="home-start-form" onSubmit={(event) => void send(event)}>
        <TextInput value={typed} autoComplete="off" spellCheck={false} aria-label="GitHub 用户名" placeholder="用户名或主页地址" invalid={!!problem}
          disabled={waiting}
          onChange={(event) => {
            setTyped(event.target.value);
            setProblem(null);
          }}
        />
        <Button type="submit" variant="primary" busy={waiting} disabled={waiting || !typed.trim()}>
          开始统计
        </Button>
      </form>
      <p className="home-start-foot" data-tone={problem ? 'error' : undefined} role={problem ? 'alert' : undefined}>
        {problem ?? '只收藏单个项目时，将项目网址粘贴到上方的输入框。'}
      </p>
    </>
  );
}

interface WordsProps {
  shell: WindowShell;
  start: Start;
  handle: StartHandle;
  stars: GitHubStars;
  busy: string | null;
  now: Date;
  onStars(): void;
}

function Words({ shell, start, handle, stars, busy, now, onStars }: WordsProps) {
  const { step, got, total } = start;
  const user = stars.user ?? '';
  const act = (name: string, label: string, ask: () => ReturnType<WindowShell['stars']['read']>, primary = false) => (
    <Button variant={primary ? 'primary' : 'secondary'} busy={busy === name} disabled={busy !== null} onClick={() => handle.press(name, ask)}>
      {label}
    </Button>
  );
  /** 不用用户管、过一会儿自己接着的：太频繁、断网、GitHub 出错 */
  const held = stars.trouble ? troubleText(stars.trouble, user, stars.until, now)
    : stars.paused ? `${stars.paused}，${stars.pausedUntil ? `${nextTimeText(stars.pausedUntil, now)} ` : '稍后'}自动继续` : null;
  const removing = act('更换', '更换用户名', () => shell.stars.remove());
  switch (step) {
    case 'counting':
      return <Said title={`正在统计 ${user} 的星标`} count={stars.counted} unit="个" note={held ?? '统计完成后，选择收藏哪些。'} acts={removing} />;
    case 'choosing': {
      const rest = restOf(stars), kept = stars.kept ?? 0;
      return (
        <Said title={`${user} 标过星的项目`} count={stars.total} unit="个"
          note={`${kept ? `其中 ${countText(kept, ' ')} 个已收藏。` : ''}项目逐个收藏，数量多时需要较长时间，期间可以离开此页。`}
          acts={
            <>
              {rest > 0 && act('全部', kept ? `收藏其余 ${countText(rest, ' ')} 个` : '全部收藏', () => shell.stars.start(true), true)}
              {act('以后', '仅收藏以后标星的', () => shell.stars.start(false), rest === 0)}
              {removing}
            </>
          }
        />
      );
    }
    case 'stuck':
      return (
        <Said title="无法读取星标" note={troubleText(stars.trouble!, user, stars.until, now).replace('在下方填写只读密钥', '在设置中填写只读密钥')}
          acts={
            <>
              <Button variant="primary" onClick={onStars}>
                前往设置
              </Button>
              {act('再试', '重试', () => shell.stars.look())}
            </>
          }
        />
      );
    case 'running':
      return <Said title="正在收藏星标项目" count={got} of={total} note={held ?? '已收藏的可以立即查找，离开此页后继续收藏。'} acts={act('暂停', '暂停', () => shell.stars.turn(false))} />;
    case 'paused':
      return (
        <Said title="已暂停收藏" count={got} of={total} note={`其余 ${countText(total - got, ' ')} 个尚未收藏，新标星的也暂不收藏。`}
          acts={act('继续', '继续收藏', () => shell.stars.turn(true), true)} />
      );
    default: {
      const old = got === 0 && stars.skipped > 0;
      return (
        <Said title={got ? '星标项目已全部收藏' : '以后标星的项目自动收藏'} count={got || null} unit="个"
          note={old ? `以前标过星的 ${countText(stars.skipped, ' ')} 个未收藏，可以在设置的「GitHub 星标」中全部保存。` : '以后在 GitHub 上标星的项目，十几分钟内自动收藏。'}
          acts={<Button onClick={handle.finish}>完成</Button>} />
      );
    }
  }
}

function Said({ title, count = null, of, unit, note, acts }: {
  title: string;
  count?: number | null;
  /** 一共几个：写成「12 / 128」 */
  of?: number;
  unit?: string;
  note: string;
  acts: ReactNode;
}) {
  const shown = useCountUp(count ?? 0);
  const progress = of === undefined ? {} : { role: 'progressbar', 'aria-label': title, 'aria-valuemin': 0, 'aria-valuemax': of, 'aria-valuenow': count ?? 0 };
  return (
    <>
      <h2>{title}</h2>
      {count !== null && (
        <div className="home-start-count" {...progress}>
          <b>{countText(shown)}</b>
          <span>{of === undefined ? unit : `/ ${countText(of)}`}</span>
        </div>
      )}
      <p>{note}</p>
      <div className="home-start-acts">{acts}</div>
    </>
  );
}

/** 还缺什么：写介绍的模型、图片生成模型。选好的写选了什么；早收的几个还没有介绍，当场补 */
function Needs({ shell, facts, onPickModel }: Pick<HomeStartProps, 'shell' | 'facts' | 'onPickModel'>) {
  const [ai, setAI] = useState<AIModels | null>(null);
  const [turn, setTurn] = useState(0);
  const [busy, setBusy] = useState(false);
  useEffect(() => {
    let here = true;
    void shell.ai.list().then((result) => here && result.ok && setAI(result.value));
    return () => void (here = false);
  }, [shell, turn]);
  if (!ai) return null;
  const pick = (feature: AIFeature) => (event: { currentTarget: HTMLElement }) => onPickModel(feature, event.currentTarget, () => setTurn((was) => was + 1));
  const intro = ai.uses.projectIntro, cover = ai.uses.projectCover;
  const old = [...facts.values()].filter((one) => one.state?.phase === 'idle').length;
  const fill = async () => {
    setBusy(true);
    const result = await shell.intros.act('fill');
    setBusy(false);
    if (result.ok) showToast('正在生成中文介绍，完成后自动显示');
    else showToast(result.reason === 'offline' ? '无法连接后台，未能生成中文介绍' : result.message, { icon: 'alert' });
  };
  return (
    <div className="home-start-needs">
      <Need icon="spark" name="中文介绍" done={!!intro && !old}
        note={!intro ? '选择模型后，新收藏的项目自动发送给它，生成中文介绍并归类。' : old ? `${countText(old, ' ')} 个较早收藏的项目尚未生成。` : '已选择模型，收藏后自动生成。'}>
        {!intro && <Button size="sm" onClick={pick('projectIntro')}>选择模型</Button>}
        {!!intro && old > 0 && <Button size="sm" busy={busy} disabled={busy} onClick={() => void fill()}>生成介绍</Button>}
      </Need>
      <Need icon="image" name="封面" done={!!cover} note={cover ? '已选择模型，在项目中点「重做封面」生成。' : '项目原有的配图自动用作封面。选择图片生成模型后，可以重做封面。'}>
        {!cover && <Button size="sm" onClick={pick('projectCover')}>选择模型</Button>}
      </Need>
    </div>
  );
}

const Need = ({ icon, name, note, done, children }: { icon: IconName; name: string; note: string; done: boolean; children: ReactNode }) => (
  <div className="home-start-need" data-need={name} data-done={done || undefined}>
    <Icon name={done ? 'checkCircle' : icon} size="md" />
    <b>{name}</b>
    <span>{note}</span>
    {children}
  </div>
);
