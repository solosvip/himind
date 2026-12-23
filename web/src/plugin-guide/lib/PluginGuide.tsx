// 安装浏览器插件那一屏（插件跟着himind走第 04 张，2026-12-07 用户定的小样）：一步一屏——顶上三步的进度（右边「稍后再装」），
// 中间一大张示意图（PluginScene：Mac 桌面上的 Chrome，鼠标演示这一步怎么做），下面左边写这一步做什么、右边这一步的按钮。
// 按钮真的叫 Chrome 打开扩展程序页、在访达里选中插件文件夹（经桥，外框去办）；没办成的原因写在这一步的说明下面。
// 开着时隔一会儿问一次插件装好了没有（pluginReady）：装好了三步全打勾、翻到「插件已连接」，按钮变 finish（第一次打开写「开始使用」）。
// 铺满窗口、盖住后面的界面（后面 inert：点不到、Tab 走不过去，照看大图的做法）；Esc 和「稍后再装」一样。
import { useEffect, useLayoutEffect, useRef, useState, type RefObject } from 'react';
import { createPortal } from 'react-dom';
import type { PluginStatus, WindowShell } from '../../bridge';
import { Button, StatusMark, StepBar } from '../../parts';
import { PluginScene } from './PluginScene';
import { pluginReady } from './pluginReady';
import './pluginGuide.css';

const STEPS = ['打开扩展程序页', '打开开发者模式', '拖入插件文件夹'] as const;
/** 开着时隔多久问一次插件装好了没有 */
const POLL = 2000;
/** 外框找不到 Chrome 时回的话以这一句开头（app/Sources/Shell/ChromeOpener.swift 的 missing）：这一屏换成只说装 Chrome */
const CHROME_MISSING = '没有找到 Google Chrome';

type Props = {
  shell: WindowShell;
  /** 装好了以后那个按钮写什么：第一次打开写「开始使用」，设置里打开的写「完成」 */
  finish: string;
  /** 装好了点 finish、点「稍后再装」、按 Esc */
  onDone: () => void;
};

export function PluginGuide({ shell, finish, onDone }: Props) {
  const [at, setAt] = useState(0);
  const [busy, setBusy] = useState(false);
  const [problem, setProblem] = useState<{ at: number; text: string } | null>(null);
  const { status, ready } = usePluginStatus(shell);
  const root = useRef<HTMLElement>(null);
  const done = useRef(onDone);
  done.current = onDone;
  useCover(root, () => done.current());

  const step = (next: number) => {
    setAt(next);
    setProblem(null);
  };
  const ask = async (doing: () => Promise<{ ok: true } | { ok: false; message: string }>, then?: () => void) => {
    setBusy(true);
    setProblem(null);
    const result = await doing();
    setBusy(false);
    if (result.ok) then?.();
    else setProblem({ at, text: result.message.startsWith(CHROME_MISSING) ? '没有找到 Google Chrome。插件装在 Chrome 里，请先安装 Chrome。' : result.message });
  };
  const open = () => void ask(() => shell.settings.openExtensionsPage(), () => step(1));
  const reveal = () => void ask(() => shell.settings.revealPlugin());
  // 这个 himind 以前连过插件：扩展程序页上可能还有原来那个（从别处装的），先移除再拖，不然装出两个
  const before = status?.seenAt != null;

  const pages = [
    {
      title: '打开 Chrome 的扩展程序页',
      desc: '点「打开扩展程序页」，Chrome 会打开上图这一页。',
      acts: (
        <>
          {problem?.at === 0 && <Button onClick={() => step(1)}>下一步</Button>}
          <Button variant="primary" icon="external" busy={busy} onClick={open}>
            打开扩展程序页
          </Button>
        </>
      ),
    },
    {
      title: '打开右上角的「开发者模式」',
      desc: '在扩展程序页的右上角，把「开发者模式」的开关打开。',
      acts: (
        <>
          <Button onClick={() => step(0)}>上一步</Button>
          <Button variant="primary" onClick={() => step(2)}>
            下一步
          </Button>
        </>
      ),
    },
    {
      title: '把插件文件夹拖进扩展程序页',
      desc: before
        ? '扩展程序页上已有「himind 保存一切」的，先点它的「移除」；再点「在访达中显示」，把选中的「浏览器插件」文件夹拖进扩展程序页。'
        : '点「在访达中显示」，把选中的「浏览器插件」文件夹拖进扩展程序页；也可以点页面上的「加载已解压的扩展程序」，选择这个文件夹。',
      acts: (
        <>
          <Button onClick={() => step(1)}>上一步</Button>
          <Button variant="primary" icon="folder" busy={busy} onClick={reveal}>
            在访达中显示
          </Button>
        </>
      ),
    },
  ];
  const page = ready
    ? {
        title: '插件已连接',
        desc: '以后在 Chrome 里看推特、公众号文章，就能把它们存进 himind。',
        acts: (
          <Button variant="primary" onClick={onDone}>
            {finish}
          </Button>
        ),
      }
    : pages[at]!;

  return createPortal(
    <main ref={root} className="guide" aria-label="安装浏览器插件" tabIndex={-1} data-step={ready ? 'done' : at}>
      <div className="guide-box">
        <header className="guide-head">
          <StepBar steps={STEPS} at={ready ? 2 : at} done={ready} />
          {!ready && (
            <Button variant="plain" size="sm" onClick={onDone}>
              稍后再装
            </Button>
          )}
        </header>
        <figure className="guide-stage">
          <PluginScene step={ready ? 3 : at} version={status?.bundled ?? null} />
        </figure>
        <section className="guide-cap" aria-live="polite">
          <div className="guide-text">
            <p className="guide-eyebrow">安装浏览器插件</p>
            <h1 className="guide-title">{page.title}</h1>
            <p className="guide-desc">{page.desc}</p>
            {!ready && problem?.at === at && (
              <p className="guide-problem" role="alert">
                {problem.text}
              </p>
            )}
            {!ready && at === 2 && problem?.at !== 2 && (
              <p className="guide-wait" role="status">
                <StatusMark state="busy" />
                正在等待插件连接
              </p>
            )}
          </div>
          <div className="guide-acts">{page.acts}</div>
        </section>
      </div>
    </main>,
    document.body,
  );
}

/** 插件现在的状态：一打开就问，之后隔 POLL 问一次；没问到（后台还没起来）先是 null。ready：装好过一回就一直算（不来回跳） */
function usePluginStatus(shell: WindowShell): { status: PluginStatus | null; ready: boolean } {
  const [status, setStatus] = useState<PluginStatus | null>(null);
  const [ready, setReady] = useState(false);
  useEffect(() => {
    let alive = true;
    const ask = async () => {
      const result = await shell.settings.plugin();
      if (!alive || !result.ok) return;
      setStatus(result.value);
      if (pluginReady(result.value, new Date())) setReady(true);
    };
    void ask();
    const timer = setInterval(() => void ask(), POLL);
    return () => {
      alive = false;
      clearInterval(timer);
    };
  }, [shell]);
  return { status, ready };
}

/** 盖住后面的界面：后面 inert，焦点挪进来，Esc 关上；关上以后焦点还给打开它的那个 */
function useCover(root: RefObject<HTMLElement | null>, close: () => void) {
  useLayoutEffect(() => {
    const behind = document.getElementById('root');
    const opener = document.activeElement instanceof HTMLElement ? document.activeElement : null;
    if (behind) behind.inert = true;
    root.current?.focus({ preventScroll: true });
    // 抢在主界面的快捷键前面（Esc 在设置里是返回），别的键也不往后传：开着时后面的界面不动
    const key = (event: KeyboardEvent) => {
      event.stopImmediatePropagation();
      if (event.key !== 'Escape') return;
      event.preventDefault();
      close();
    };
    window.addEventListener('keydown', key, true);
    return () => {
      window.removeEventListener('keydown', key, true);
      if (behind) behind.inert = false;
      opener?.focus({ preventScroll: true });
    };
    // 只在打开时挂一次
  }, []);
}
