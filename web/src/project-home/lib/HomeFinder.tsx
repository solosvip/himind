// 首页那个大输入框（GitHub这条线第 11 张，照搬 HiGitHub 的 finder）：打字就找，中文还在拼的时候先不找；空着时轮流写几种说法；
// 右边是认出来的时间（点一下去掉）、「清除」、个数。往下滚，它缩成一条停在工具栏下面。
// ↓ 到墙上去，↩ 打开第一个，⌘↩ 在 GitHub 上打开第一个；在别处按 / 回到这里。
import { useEffect, useRef, useState, type KeyboardEvent } from 'react';
import { Icon } from '../../icons';
import { isComposing, layerOpen, reducedMotion, scrollParent } from '../../parts';
import { countText } from '../../shared';
import { useCountUp } from './useCountUp';
import type { TimeCue } from './timeCue';
import './homeFinder.css';

const EXAMPLES = ['给视频加字幕', '上个月收藏的 Claude 技能', '去年 12 月', '自托管 邮件', '公众号排版', '把网页转为 PPT', 'github.com/作者/项目'];
const EXAMPLE_MS = 3600;

export interface HomeFinderProps {
  text: string;
  onText(text: string): void;
  time: TimeCue | null;
  onClearTime(): void;
  /** 给了条件：能一下全清掉 */
  clearable: boolean;
  onClear(): void;
  count: number;
  total: number;
  /** 照条件筛过：写成「12 / 380 个项目」，数字下面垫一道黄 */
  narrowed: boolean;
  onDown(): void;
  onEnter(): void;
  onVisit(): void;
  onFocus(on: boolean): void;
}

/** 焦点放进大输入框、选中里面的字；不在首页时回 false */
export function focusHomeFinder(): boolean {
  const input = document.querySelector<HTMLInputElement>('.home-find-input');
  input?.focus({ preventScroll: true });
  input?.select();
  return input !== null;
}

export function HomeFinder(props: HomeFinderProps) {
  const { text, onText, time, clearable, count, total, narrowed } = props;
  const root = useRef<HTMLDivElement>(null);
  const input = useRef<HTMLInputElement>(null);
  /** 输入法正在拼的那一截，拼完才算数 */
  const [composing, setComposing] = useState<string | null>(null);
  const shown = useCountUp(narrowed ? count : total);
  const said = composing ?? text;
  useStuck(root);
  useSlash();

  function onKeyDown(event: KeyboardEvent<HTMLInputElement>) {
    if (isComposing(event.nativeEvent)) return;
    if (event.key === 'ArrowDown') props.onDown();
    else if (event.key === 'Enter' && event.metaKey) props.onVisit();
    else if (event.key === 'Enter' && !event.shiftKey) props.onEnter();
    else return;
    event.preventDefault();
    event.stopPropagation();
  }

  return (
    <div ref={root} className="home-find">
      <div className="home-find-row">
        <label className="home-find-field">
          <Icon name="search" size="xl" />
          <span className="home-find-box">
            <input
              ref={input}
              className="home-find-input"
              type="text"
              value={said}
              aria-label="查找 GitHub 项目"
              autoComplete="off"
              spellCheck={false}
              onChange={(event) => {
                if (composing !== null) setComposing(event.target.value);
                else onText(event.target.value);
              }}
              onCompositionStart={() => setComposing(text)}
              onCompositionEnd={(event) => {
                setComposing(null);
                onText(event.currentTarget.value);
              }}
              onKeyDown={onKeyDown}
              onFocus={() => props.onFocus(true)}
              onBlur={() => props.onFocus(false)}
            />
            <Ghost hidden={said.length > 0} />
          </span>
        </label>
        <div className="home-find-side">
          {time && (
            <button type="button" className="home-find-time part-focus" aria-label={`时间：${time.label}，点按以移除`} onClick={props.onClearTime}>
              <Icon name="clock" size="sm" />
              {time.label}
              <Icon name="close" size="sm" />
            </button>
          )}
          {clearable && (
            <button
              type="button"
              className="home-find-clear part-focus"
              onClick={() => {
                props.onClear();
                input.current?.focus({ preventScroll: true });
              }}
            >
              清除
            </button>
          )}
          <span className="home-find-count" data-narrowed={narrowed || undefined} data-count={narrowed ? count : total}>
            <b>{countText(shown, ' ')}</b>
            <span>{narrowed ? `/ ${countText(total, ' ')} 个项目` : '个项目'}</span>
          </span>
        </div>
      </div>
    </div>
  );
}

/** 空着时：一句提示，后面轮流写几种说法；窄得写不下时后半句不出 */
function Ghost({ hidden }: { hidden: boolean }) {
  const [at, setAt] = useState(0);
  useEffect(() => {
    if (hidden || reducedMotion()) return;
    const timer = setInterval(() => !document.hidden && setAt((n) => (n + 1) % EXAMPLES.length), EXAMPLE_MS);
    return () => clearInterval(timer);
  }, [hidden]);
  return (
    <span className="home-find-ghost" aria-hidden="true" data-hidden={hidden || undefined}>
      <span>描述要找的项目</span>
      <span key={at} className="home-find-eg">
        例如「{EXAMPLES[at]}」
      </span>
    </span>
  );
}

/** 滚过去了没有：滚到只剩底下那一条时记上 data-stuck，字和图标跟着缩小（homeFinder.css） */
function useStuck(root: React.RefObject<HTMLDivElement | null>) {
  useEffect(() => {
    const self = root.current, area = scrollParent(self), home = self?.parentElement;
    if (!self || !area || !home) return;
    const look = () => {
      const top = area.getBoundingClientRect().top + (parseFloat(getComputedStyle(area).paddingTop) || 0);
      const slack = self.offsetHeight - (parseFloat(getComputedStyle(self).getPropertyValue('--stuck-h')) || 0);
      self.toggleAttribute('data-stuck', home.getBoundingClientRect().top <= top - slack);
    };
    look();
    area.addEventListener('scroll', look, { passive: true });
    return () => area.removeEventListener('scroll', look);
  }, [root]);
}

function useSlash() {
  useEffect(() => {
    const onKey = (event: globalThis.KeyboardEvent) => {
      if (event.key !== '/' || event.metaKey || event.ctrlKey || event.altKey || isComposing(event) || layerOpen()) return;
      if (event.target instanceof Element && event.target.closest('input, textarea, select, [contenteditable]')) return;
      if (focusHomeFinder()) event.preventDefault();
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, []);
}
