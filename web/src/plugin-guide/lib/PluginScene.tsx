// 安装插件那一屏上面的示意图（2026-12-07 用户定的小样）：画一块 Mac 桌面：菜单栏、一扇 Chrome（第 3 步再加一扇访达），一个会动的鼠标演示这一步怎么做。
// 这是一张画：不能点、读屏不念。坐标和字号是画图用的（viewBox 960×540，跟着图缩，和图标的轮廓一样算画的一部分，写在画里）；
// 颜色是 DESIGN.md「安装引导示意图」那一组，单独生成一张颜色卡（styles 里的 guideIllustration.css，只这里用，这里引入），动作在 pluginScene.css。
import type { ReactNode, SVGProps } from 'react';
import '../../styles/guideIllustration.css';
import './pluginScene.css';

type Mode = 'open' | 'toggle' | 'drop' | 'done';
const MODES: readonly Mode[] = ['open', 'toggle', 'drop', 'done'];

/** step：0 打开扩展程序页、1 打开开发者模式、2 拖入插件文件夹、3 已连接；version：himind 带的插件是哪一版，画在插件卡片上（不知道不写） */
export function PluginScene({ step, version }: { step: number; version: string | null }) {
  const mode = MODES[step] ?? 'open';
  const drop = mode === 'drop';
  return (
    <svg key={mode} className="ill" data-mode={mode} viewBox="0 0 960 540" aria-hidden="true">
      <defs>
        <filter id="ill-shadow" x="-20%" y="-20%" width="140%" height="150%">
          <feDropShadow dx="0" dy="14" stdDeviation="18" floodOpacity=".22" />
        </filter>
        <filter id="ill-cursor-shadow" x="-50%" y="-50%" width="200%" height="200%">
          <feDropShadow dx="0" dy="1.2" stdDeviation="1.2" floodOpacity=".4" />
        </filter>
        <clipPath id="ill-chrome-clip">
          <rect width="720" height="460" rx="12" />
        </clipPath>
        <linearGradient id="ill-folder-front" x1="0" y1="0" x2="0" y2="1">
          <stop className="ill-folder-top" offset="0" />
          <stop className="ill-folder-bottom" offset="1" />
        </linearGradient>
      </defs>
      <MenuBar app={drop ? '访达' : 'Chrome'} />
      <Chrome x={drop ? 210 : 120} y={48} mode={mode} version={version} />
      {drop && <Finder />}
      {mode === 'toggle' && <Ripple x={786} y={159} />}
      {(mode === 'toggle' || drop) && <Hand ghost={drop} />}
    </svg>
  );
}

/** 画里各种字的字号（viewBox 里的单位，跟着图缩） */
const SIZE = {
  app: 12.5,
  menu: 12.5,
  ui: 12.5,
  head: 16,
  hint: 12,
  btn: 12,
  link: 11,
  name: 12.5,
  small: 10.5,
  tiny: 10,
  title: 13,
  label: 11,
  drop: 20,
} as const;

/** 画里的一段字：kind 定字号（SIZE）和样子（pluginScene.css 的 .ill-t-kind） */
function T({ kind, children, ...at }: { kind: keyof typeof SIZE; children: ReactNode } & SVGProps<SVGTextElement>) {
  return (
    <text className={`ill-t ill-t-${kind}`} fontSize={SIZE[kind]} {...at}>
      {children}
    </text>
  );
}

const MENUS = {
  Chrome: ['文件', '编辑', '显示', '历史记录', '书签', '个人资料', '标签页', '窗口', '帮助'],
  访达: ['文件', '编辑', '显示', '前往', '窗口', '帮助'],
} as const;

/** 屏幕最上面的菜单栏：最前面的程序名加粗，跟着它的菜单 */
function MenuBar({ app }: { app: keyof typeof MENUS }) {
  const items = MENUS[app];
  const wide = (s: string) => [...s].reduce((n, c) => n + (c.charCodeAt(0) > 255 ? 12 : 7.4), 0);
  let x = 22 + wide(app) + 20;
  return (
    <g className="ill-menubar">
      <rect width="960" height="24" />
      <T kind="app" x="22" y="16.5">
        {app}
      </T>
      {items.map((m) => {
        const at = x;
        x += wide(m) + 18;
        return (
          <T key={m} kind="menu" x={at} y="16.5">
            {m}
          </T>
        );
      })}
      <T kind="menu" x="938" y="16.5" textAnchor="end">
        9:41
      </T>
    </g>
  );
}

function Lights({ x, y, gap, r }: { x: number; y: number; gap: number; r: number }) {
  return (
    <g>
      <circle className="ill-light-close" cx={x} cy={y} r={r} />
      <circle className="ill-light-min" cx={x + gap} cy={y} r={r} />
      <circle className="ill-light-zoom" cx={x + gap * 2} cy={y} r={r} />
    </g>
  );
}

function Puzzle({ x, y }: { x: number; y: number }) {
  return <path className="ill-icon" transform={`translate(${x} ${y})`} d="M1 4.5h3a2 2 0 1 1 4 0h3v3a2 2 0 1 1 0 4v3H1z" />;
}

/** Chrome 窗口（720×460）：标签条、地址栏、扩展程序页。mode 决定开发者模式开没开、哪里在动 */
function Chrome({ x, y, mode, version }: { x: number; y: number; mode: Mode; version: string | null }) {
  const dev = mode === 'drop' || mode === 'done';
  return (
    <g transform={`translate(${x} ${y})`}>
      <g className="ill-win">
        <rect className="ill-surface" width="720" height="460" rx="12" filter="url(#ill-shadow)" />
        <g clipPath="url(#ill-chrome-clip)">
          <rect className="ill-frame" width="720" height="40" />
          <Lights x={20} y={20} gap={20} r={6} />
          <path className="ill-surface" d="M74 40Q82 40 82 32V16Q82 8 90 8H292Q300 8 300 16V32Q300 40 308 40Z" />
          <Puzzle x={97} y={17} />
          <T kind="ui" x="117" y="28.5">
            扩展程序
          </T>
          <path className="ill-line" d="M281 20.5l7 7m0-7l-7 7" />
          <path className="ill-line" d="M318 24h12m-6-6v12" />
          <rect className="ill-surface" y="40" width="720" height="44" />
          <path className="ill-line" d="M31 62H18m5.5-5.5L18 62l5.5 5.5" />
          <path className="ill-line ill-line-off" d="M45 62h13m-5.5-5.5L58 62l-5.5 5.5" />
          <path className="ill-line" d="M82.6 58.2a6.2 6.2 0 1 0 .9 6.2M83.4 53.8v4.6h-4.6" />
          {mode === 'open' && <rect className="ill-ring" x="91" y="45" width="538" height="34" rx="17" />}
          <rect className="ill-field" x="96" y="49" width="528" height="26" rx="13" />
          <T kind="ui" x="116" y="66.5">
            chrome://extensions
          </T>
          <Puzzle x={636} y={55} />
          <circle className="ill-avatar" cx="674" cy="62" r="9" />
          <g className="ill-dot">
            <circle cx="701" cy="56.5" r="1.7" />
            <circle cx="701" cy="62" r="1.7" />
            <circle cx="701" cy="67.5" r="1.7" />
          </g>
          <rect className="ill-page" y="84" width="720" height="376" />
          <rect className="ill-surface" y="84" width="720" height="52" />
          <rect className="ill-hair" y="135.5" width="720" height="1" />
          <path className="ill-line" d="M20 103.5h15M20 110h15M20 116.5h15" />
          <T kind="head" x="46" y="116">
            扩展程序
          </T>
          <rect className="ill-field" x="232" y="96" width="256" height="28" rx="14" />
          <circle className="ill-line" cx="252" cy="109" r="4.6" />
          <path className="ill-line" d="M255.4 112.4l3.6 3.6" />
          <T kind="hint" x="266" y="114.5">
            搜索扩展程序
          </T>
          {mode === 'toggle' && <rect className="ill-halo" x="560" y="96" width="136" height="30" rx="15" />}
          <T kind="ui" x="640" y="114.5" textAnchor="end">
            开发者模式
          </T>
          <rect className="ill-track" data-on={dev || undefined} x="650" y="101" width="36" height="20" rx="10" />
          <circle className="ill-knob" data-on={dev || undefined} cx="660" cy="111" r="8" />
          {(dev || mode === 'toggle') && <DevRow />}
          <g transform={`translate(0 ${dev ? 196 : 152})`}>
            <g className="ill-cards">
              {[0, 1, 2, 3, 4].map((i) => (
                <Card key={i} i={i} />
              ))}
            </g>
          </g>
          {dev && <Mine done={mode === 'done'} version={version} />}
          {mode === 'drop' && <DropVeil />}
        </g>
        <rect className="ill-edge" width="720" height="460" rx="12" />
      </g>
    </g>
  );
}

/** 开发者模式打开后多出来的一行按钮 */
function DevRow() {
  const buttons = [
    { x: 20, w: 152, text: '加载已解压的扩展程序' },
    { x: 182, w: 104, text: '打包扩展程序' },
    { x: 296, w: 58, text: '更新' },
  ];
  return (
    <g className="ill-devrow">
      <rect className="ill-surface" y="136" width="720" height="44" />
      <rect className="ill-hair" y="179.5" width="720" height="1" />
      {buttons.map((b) => (
        <g key={b.text}>
          <rect className="ill-btn" x={b.x} y="145" width={b.w} height="26" rx="13" />
          <T kind="btn" x={b.x + b.w / 2} y="162" textAnchor="middle">
            {b.text}
          </T>
        </g>
      ))}
    </g>
  );
}

const slot = (i: number) => ({ x: 20 + (i % 3) * 232, y: Math.floor(i / 3) * 126 });

/** 别的扩展程序：只画轮廓，不写字 */
function Card({ i }: { i: number }) {
  const { x, y } = slot(i);
  return (
    <g transform={`translate(${x} ${y})`}>
      <rect className="ill-card" width="216" height="112" rx="10" />
      <rect className={`ill-tone ill-tone-${i}`} x="14" y="14" width="32" height="32" rx="8" />
      <rect className="ill-bar" x="56" y="19" width={[96, 78, 104, 70, 88][i]} height="8" rx="4" />
      <rect className="ill-bar-2" x="56" y="33" width="34" height="6" rx="3" />
      <rect className="ill-bar-3" x="14" y="58" width="186" height="6" rx="3" />
      <rect className="ill-bar-3" x="14" y="70" width={[132, 150, 118, 160, 140][i]} height="6" rx="3" />
      <CardFoot />
    </g>
  );
}

function CardFoot() {
  return (
    <g>
      <T kind="link" x="14" y="99">
        详情
      </T>
      <T kind="link" x="48" y="99">
        移除
      </T>
      <rect className="ill-track" data-on x="174" y="88" width="28" height="15" rx="7.5" />
      <circle className="ill-knob-sm" cx="194.5" cy="95.5" r="5.5" />
    </g>
  );
}

/** 装上以后多出来的「himind 保存一切」：拖进去那一步弹出来，已连接那一屏静静放着、打个勾 */
function Mine({ done, version }: { done: boolean; version: string | null }) {
  const { x, y } = slot(5);
  return (
    <g transform={`translate(${x + 108} ${196 + y + 56})`}>
      <g className="ill-mine" data-done={done || undefined}>
        <g transform="translate(-108 -56)">
          <rect className="ill-mine-ring" x="-4" y="-4" width="224" height="120" rx="13" />
          <rect className="ill-card" width="216" height="112" rx="10" />
          <g transform="translate(14 14)">
            <rect className="ill-brand" width="32" height="32" rx="7.5" />
            <rect className="ill-brand-back" x="8" y="6" width="16" height="20" rx="2.5" transform="rotate(-3 16 28.5)" />
            <rect className="ill-brand-back" x="8" y="6" width="16" height="20" rx="2.5" transform="rotate(3 16 28.5)" />
            <rect className="ill-brand-sheet" x="8" y="6" width="16" height="20" rx="2.5" />
            <rect className="ill-brand-line" x="10" y="10" width="6" height="2" rx="1" />
            <rect className="ill-brand-pic" x="10" y="14" width="12" height="8" rx="1.5" />
            <path className="ill-brand-ribbon" d="M18 6H22V12L20 10.5L18 12Z" />
          </g>
          <T kind="name" x="56" y="27">
            himind 保存一切
          </T>
          {version && (
            <T kind="small" x="56" y="41">
              {version}
            </T>
          )}
          <T kind="small" x="14" y="65">
            将页面已加载的推文、公众号文章
          </T>
          <T kind="small" x="14" y="79">
            发送至本机 himind。
          </T>
          <CardFoot />
          {done && (
            <g transform="translate(212 4)">
              <circle className="ill-check" r="12" />
              <path className="ill-check-mark" d="M-5 0.5l3.4 3.4L5.2-3.4" />
            </g>
          )}
        </g>
      </g>
    </g>
  );
}

/** 拖到扩展程序页上方时盖住整页的那层：拖放以安装 */
function DropVeil() {
  return (
    <g className="ill-veil">
      <rect className="ill-veil-bg" y="84" width="720" height="376" />
      <rect className="ill-veil-edge" x="14" y="98" width="692" height="348" rx="14" />
      <T kind="drop" x="360" y="278" textAnchor="middle">
        拖放以安装
      </T>
    </g>
  );
}

function Folder({ x, y, k = 1 }: { x: number; y: number; k?: number }) {
  return (
    <g transform={`translate(${x} ${y}) scale(${k})`}>
      <path className="ill-folder-back" d="M0 6Q0 0 6 0H19Q22.5 0 24.6 2.8L27 6H50Q56 6 56 12V38Q56 44 50 44H6Q0 44 0 38Z" />
      <rect className="ill-folder-front" y="11" width="56" height="33" rx="5" />
    </g>
  );
}

/** 访达窗口：himind 的文件夹里选中「浏览器插件」——「在访达中显示」打开的就是这个样子。摆在开发者那一行下面，不挡「加载已解压的扩展程序」 */
function Finder() {
  const rows = [42, 50, 36, 46];
  return (
    <g transform="translate(36 240)">
      <g className="ill-finder">
        <rect className="ill-surface" width="300" height="250" rx="14" filter="url(#ill-shadow)" />
        <rect className="ill-sidebar" x="8" y="8" width="88" height="234" rx="10" />
        <Lights x={22} y={24} gap={17} r={5.5} />
        <T kind="tiny" x="18" y="58">
          个人收藏
        </T>
        {rows.map((w, i) => (
          <g key={w} transform={`translate(18 ${71 + i * 22})`}>
            <rect className="ill-side-ic" width="10" height="10" rx="2.5" />
            <rect className="ill-bar-2" x="16" y="2" width={w} height="6" rx="3" />
          </g>
        ))}
        <path className="ill-line" d="M118 19.5l-5 5 5 5" />
        <path className="ill-line ill-line-off" d="M132 19.5l5 5-5 5" />
        <T kind="title" x="150" y="29">
          himind
        </T>
        <rect className="ill-select" x="157" y="72" width="82" height="66" rx="9" />
        <Folder x={166} y={82} k={64 / 56} />
        <rect className="ill-label" x="158" y="145" width="80" height="19" rx="5" />
        <T kind="label" x="198" y="158.5" textAnchor="middle">
          浏览器插件
        </T>
        <rect className="ill-edge" width="300" height="250" rx="14" />
      </g>
    </g>
  );
}

/** 点下去那一下的水波 */
function Ripple({ x, y }: { x: number; y: number }) {
  return (
    <g transform={`translate(${x} ${y})`}>
      <circle className="ill-ripple" r="16" />
    </g>
  );
}

/** 鼠标：尖在 (0,0)。拖文件夹那一步，手上还带着一个半透明的文件夹 */
function Hand({ ghost }: { ghost: boolean }) {
  return (
    <g className="ill-hand">
      {ghost && (
        <g className="ill-ghost">
          <Folder x={-32} y={-25} k={64 / 56} />
        </g>
      )}
      <g className="ill-press">
        <path
          className="ill-cursor"
          filter="url(#ill-cursor-shadow)"
          transform="scale(1.45)"
          d="M0 0V16.6L4 12.9L6.7 19L9.4 17.8L6.8 11.9H12.2Z"
        />
      </g>
    </g>
  );
}
