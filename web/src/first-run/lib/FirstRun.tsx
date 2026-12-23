// 第一次打开 himind（第 1 段第 36 张，推特这条线第 22 张定的样子）：第一屏只问资料库放哪，点「继续」定下；
// 第二屏装浏览器插件（插件跟着himind走第 04 张：插件已经连上就跳过），「开始使用」「稍后再装」都进主界面。
// 别的（手机收集、备份、AI 模型……）进去以后再设，权限也等用到时再要。外框说了 setup 才出这一屏，不是第一次打开不出。
// 选到网盘同步的文件夹时劝阻：说清为什么，「更换位置」换成主按钮，「继续」改写「仍存放在此处」。
import { useEffect, useRef, useState, type ReactNode } from 'react';
import type { LibraryOffer, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { Button, IconBadge, tokenPx } from '../../parts';
import { PluginGuide, pluginReady } from '../../plugin-guide';
import './firstRun.css';

/** 定好资料库以后问插件连没连上，最多等这么久（后台刚起来、没回话就当没连上，出第二屏：第二屏自己接着问） */
const PLUGIN_WAIT = 1500;

/** 还没定资料库放哪时出第一屏，定好了（或者不是第一次打开）照常是 children。
 *  外框说 ready 的回话里 setup 排在 active 前面：听到其中一句才决定出哪一屏，之前只露一张白纸（几毫秒），主界面不先闪一下 */
export function FirstRun({ shell, children }: { shell: WindowShell; children: ReactNode }) {
  const [state, setState] = useState(() => ({ heard: false, offer: shell.setup.pending() }));
  const [plugin, setPlugin] = useState(false);
  useEffect(
    () =>
      shell.subscribe((event) => {
        if (event.type === 'setup' || event.type === 'active') setState({ heard: true, offer: shell.setup.pending() });
      }),
    [shell],
  );
  if (state.offer) {
    const done = () => {
      setState({ heard: true, offer: null });
      setPlugin(true);
    };
    return <LibraryChoice shell={shell} first={state.offer} onDone={done} />;
  }
  if (plugin) return <PluginStep shell={shell} onDone={() => setPlugin(false)} />;
  return state.heard ? children : null;
}

/** 第二屏：先问插件连没连上，连上了直接进主界面；问的那一下（最多 PLUGIN_WAIT）还是一张白纸，不先闪出第二屏 */
function PluginStep({ shell, onDone }: { shell: WindowShell; onDone: () => void }) {
  const [show, setShow] = useState(false);
  const done = useRef(onDone);
  done.current = onDone;
  useEffect(() => {
    let alive = true;
    const late = new Promise<null>((resolve) => setTimeout(() => resolve(null), PLUGIN_WAIT));
    void Promise.race([shell.settings.plugin(), late]).then((result) => {
      if (!alive) return;
      if (result?.ok && pluginReady(result.value, new Date())) done.current();
      else setShow(true);
    });
    return () => {
      alive = false;
    };
  }, [shell]);
  return show ? <PluginGuide shell={shell} finish="开始使用" onDone={onDone} /> : <main className="first-run" aria-busy="true" />;
}

function LibraryChoice({ shell, first, onDone }: { shell: WindowShell; first: LibraryOffer; onDone: () => void }) {
  const [offer, setOffer] = useState(first);
  const [busy, setBusy] = useState<'pick' | 'use' | null>(null);
  const [problem, setProblem] = useState<string | null>(null);
  const another = useRef<HTMLButtonElement>(null);
  const start = useRef<HTMLButtonElement>(null);

  // 这一屏顶上没有按钮：红绿灯照主界面的位置摆，整条都拿来拖窗口（主界面出来以后它自己再报）
  useEffect(() => {
    shell.placeTraffic(tokenPx('--traffic-x'), tokenPx('--win-inset') + tokenPx('--block-inset') + tokenPx('--tb-band') / 2);
    shell.reportControls([]);
  }, [shell]);

  const pick = async () => {
    setBusy('pick');
    setProblem(null);
    const picked = await shell.setup.pick();
    setBusy(null);
    if (!picked.ok) return setProblem(`更换失败：${picked.message}`);
    if (!picked.value) return;
    setOffer(picked.value);
    // 焦点跟着主按钮走：选到网盘里的，↩ 是再换一个，不是「仍存放在此处」（点按钮不会把焦点挪过去，在原来的按钮上）
    (picked.value.cloud ? another : start).current?.focus();
  };

  const use = async () => {
    setBusy('use');
    setProblem(null);
    const used = await shell.setup.use(offer.path);
    setBusy(null);
    // 已经定好了（别处点过了）也进主界面
    if (used.ok || !shell.setup.pending()) onDone();
    else setProblem(`设置失败：${used.message}`);
  };

  const cloud = offer.cloud;
  return (
    <main className="first-run" aria-label="第一次打开 himind">
      <div className="first-run-box">
        <IconBadge icon="library" />
        <h1 className="first-run-title">选择资料库的位置</h1>
        <p className="first-run-lead">所有收藏均保存在此文件夹中。每条收藏对应一个文件夹，正文为 Markdown 文件，可直接交给 AI 读取；更换电脑时拷贝整个文件夹即可。</p>
        <section className="first-run-card" data-surface="group" aria-label="资料库的位置">
          <span className="first-run-folder">
            <Icon name="folder" size="lg" />
          </span>
          <div className="first-run-text">
            <div className="first-run-shown">{offer.shown}</div>
            <div className="first-run-path">{offer.path}</div>
          </div>
          <Button ref={another} size="sm" variant={cloud ? 'primary' : 'secondary'} busy={busy === 'pick'} aria-disabled={busy === 'use' || undefined} onClick={() => void pick()}>
            更换位置
          </Button>
        </section>
        {cloud && (
          <p className="first-run-warn" role="alert">
            <span className="first-run-warn-icon">
              <Icon name="alert" size="md" />
            </span>
            <span>
              此文件夹位于「{cloud}」中。资料库的数据库在同步时容易损坏，「优化存储」还会将图片移到云端，本机仅保留占位文件。建议选择不同步的文件夹；如需备份，可稍后在设置的「备份」中添加。
            </span>
          </p>
        )}
        {problem && (
          <p className="first-run-problem" role="alert">
            {problem}
          </p>
        )}
        <div className="first-run-acts">
          <Button ref={start} variant={cloud ? 'secondary' : 'primary'} busy={busy === 'use'} aria-disabled={busy === 'pick' || undefined} autoFocus onClick={() => void use()}>
            {cloud ? '仍存放在此处' : '继续'}
          </Button>
        </div>
        <p className="first-run-foot">手机收集、备份、AI 模型等，可稍后在侧栏底部的「开始使用」中逐项设置。</p>
      </div>
    </main>
  );
}
