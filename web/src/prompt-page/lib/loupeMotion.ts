// 指着胶片上的一处，那一刻浮出来放大：停一小会儿才出来，鼠标走到哪跳到哪，停住就接着放，胶片上那条白线跟着走。
// 鼠标一动就要跟上：在哪、第几秒、多大都直接改元素。整面墙共用一份，画在墙上面那一层（Loupe）。
import { reducedMotion, scrollParent, tokenMs } from '../../parts';
import { clockText } from '../../shared';
import type { FilmPoint } from './FilmCell';
import { frameAt, spotAt } from './filmRows';
import { filmSpace, px } from './sizes';

/** 指着多久才出来；停住多久接着放；移开多久收起来 */
const OPEN_MS = 140, REST_MS = 300, LEAVE_MS = 60;
/** 和胶片隔多远；离工具栏、窗口底边至少多远 */
const APART = 14, CLEAR = 6;

export class LoupeMotion {
  private at: FilmPoint | null = null;
  private on = false;
  private timers = { open: 0, rest: 0, leave: 0, hide: 0 };
  private frame = 0;
  /** 正在跳的时候又要去的地方：只记最后一个 */
  private want: number | null = null;
  private readonly still: HTMLImageElement;
  private readonly video: HTMLVideoElement;
  private readonly clock: HTMLElement;

  constructor(private readonly box: HTMLElement, private readonly line: HTMLElement) {
    this.still = box.querySelector('img')!;
    this.video = box.querySelector('video')!;
    this.clock = box.querySelector('span')!;
    this.video.addEventListener('loadedmetadata', () => this.at && this.seek(this.at.seconds));
    this.video.addEventListener('seeked', () => {
      this.video.dataset.ready = '';
      const { want } = this;
      this.want = null;
      if (want !== null) this.seek(want);
    });
  }

  point(at: FilmPoint) {
    window.clearTimeout(this.timers.leave);
    const fresh = this.at?.strip !== at.strip;
    if (fresh) this.close();
    this.at = at;
    if (fresh) this.timers.open = window.setTimeout(() => this.open(at.strip), OPEN_MS);
    if (!this.on) return;
    this.video.pause();
    this.seek(at.seconds);
    this.place(at);
    this.mark(at.seconds);
    this.rest();
  }

  /** now：马上收（滚起来了、点开了），不然等一下：可能只是从一截挪到另一截 */
  hide(now = false) {
    window.clearTimeout(this.timers.leave);
    if (now) this.close();
    else this.timers.leave = window.setTimeout(() => this.close(), LEAVE_MS);
  }

  quit() {
    this.close();
    window.clearTimeout(this.timers.hide);
    this.video.removeAttribute('src');
    this.video.load();
  }

  private open(strip: HTMLElement) {
    const { at, box, line, still, video } = this;
    if (!at || at.strip !== strip) return;
    this.on = true;
    window.clearTimeout(this.timers.hide);
    still.src = frameAt(at.seconds, at.clip.frames) ?? '';
    delete video.dataset.ready;
    if (video.getAttribute('src') === at.clip.src) this.seek(at.seconds);
    else video.src = at.clip.src!;
    box.hidden = line.hidden = false;
    this.place(at);
    this.mark(at.seconds);
    void box.offsetWidth;
    box.dataset.on = '';
    this.rest();
  }

  private close() {
    for (const one of ['open', 'rest', 'leave'] as const) window.clearTimeout(this.timers[one]);
    cancelAnimationFrame(this.frame);
    this.at = this.want = null;
    if (!this.on) return;
    this.on = false;
    this.video.pause();
    this.line.hidden = true;
    delete this.box.dataset.on;
    // 淡完再撤走：留在那儿会把墙底下撑长
    this.timers.hide = window.setTimeout(() => void (this.box.hidden = true), tokenMs('--t-control'));
  }

  private seek(seconds: number) {
    const { video } = this;
    if (!video.readyState) return;
    if (video.seeking) this.want = seconds;
    else video.currentTime = seconds;
  }

  /** 停住了：接着往下放。减少动态效果时停在那一刻 */
  private rest() {
    window.clearTimeout(this.timers.rest);
    cancelAnimationFrame(this.frame);
    if (reducedMotion()) return;
    this.timers.rest = window.setTimeout(() => {
      const { video } = this;
      if (!this.on || !video.readyState) return this.on ? this.rest() : undefined;
      video.play().catch(() => undefined);
      const step = () => {
        if (!video.paused && !video.seeking && 'ready' in video.dataset) this.mark(video.currentTime);
        this.frame = requestAnimationFrame(step);
      };
      this.frame = requestAnimationFrame(step);
    }, REST_MS);
  }

  /** 平时在那一行胶片上面；上面放不下就在下面，两边都放不下就小一点 */
  private place({ strip, lines, high, clip, seconds, x }: FilmPoint) {
    const { box } = this, host = box.offsetParent!.getBoundingClientRect(), its = strip.getBoundingClientRect(), area = scrollParent(box)!;
    const { top: lid, bottom: floor } = area.getBoundingClientRect(), top = its.top + spotAt(lines, seconds).line * (high + filmSpace().cut);
    const room = [top - APART - CLEAR - lid - (parseFloat(getComputedStyle(area).paddingTop) || 0), floor - top - high - APART - CLEAR] as const;
    const tall = px(clip.width >= clip.height ? '--prompt-loupe' : '--prompt-loupe-tall'), above = room[0] >= tall || room[1] < Math.min(tall, room[0]);
    const h = Math.round(Math.min(tall, room[above ? 0 : 1])), w = Math.round((h * clip.width) / clip.height);
    const left = Math.min(Math.max(its.left, host.right - w), Math.max(its.left, x - w / 2));
    const y = above ? top - APART - h : top + high + APART;
    Object.assign(box.style, { width: `${w}px`, height: `${h}px`, left: `${Math.round(left - host.left)}px`, top: `${Math.round(y - host.top)}px` });
    box.dataset.side = above ? 'up' : 'down';
  }

  /** 白线停在这一刻，角上写几分几秒 */
  private mark(seconds: number) {
    const { strip, lines, high } = this.at!, { line, x } = spotAt(lines, seconds);
    const host = this.box.offsetParent!.getBoundingClientRect(), its = strip.getBoundingClientRect();
    this.line.style.transform = `translate(${its.left - host.left + x}px, ${its.top - host.top + line * (high + filmSpace().cut)}px)`;
    this.line.style.height = `${high}px`;
    this.clock.textContent = clockText(seconds);
  }
}
