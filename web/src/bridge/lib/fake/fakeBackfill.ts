// 假外框里的补下载（媒体下载第 02 张，照后台 app/Sources/Agent/Window/BackfillRoutes.swift 的样子回）：记在内存里，刷新复原。
// 检查经 window.__fakeShell.settings.backfill 摆布：missing 是勾着的来源里还没下的（什么都不下时后台回 0），local 是已经下好的占多少
// （singles 是其中单独下载的，另算、不含在 bytes、files 里；删的时候不带 singles: true 就留着，下载与导出第 05 张）；
// askTools 是 true 时（下载工具没下过，哔哩哔哩这条线第 06 张）开始没带 tools 的回 412；开始以后一步补 perStep 件，补完回到没在补；phase 摆成 resting、restUntil 摆个时间就是在歇。暂停了停在那里，接着从那里走。
import {
  BACKFILL_PATH, BACKFILL_PAUSE_PATH, BACKFILL_PLAN_PATH, BACKFILL_START_PATH, LOCAL_MEDIA_PATH, LOCAL_MEDIA_REMOVE_PATH,
} from '../backfillProtocol';
import { BILI_TOOLS_NEED, YOUTUBE_TOOLS_NEED_STATUS } from '../youtubeToolsProtocol';
import { later } from './pace';

type Plan = { images: number; videos: number; bytes: number; seconds: number };
type Choice = { images: string[]; videos: string[] };

export interface FakeBackfillControls {
  phase: 'idle' | 'running' | 'resting' | 'paused';
  done: number;
  total: number;
  restUntil: string | null;
  missing: Plan;
  local: { bytes: number; files: number; singles?: { bytes: number; files: number } };
  /** 每一步补几件 */
  perStep: number;
  askTools: boolean;
  /** 收到的要补多少、开始、量已下好的、删掉，各是哪几样（看网页问的是哪些来源的图片、视频）；删掉时单独下载的一起删没有 */
  asked: ({ path: string; singles?: boolean; tools?: boolean } & Choice)[];
}

type Reply = { status: number; body: unknown };
type Route = (body: string | undefined) => Reply;
const NONE: Plan = { images: 0, videos: 0, bytes: 0, seconds: 0 };
/** 和后台一样按慢速估：每件平均隔 2 秒、下 1 秒 */
const PER_ITEM = 3;

/** downloading：有没有在下的（总开关关着、Instagram 也没勾时后台回的 missing 是 0）；freed：删掉了多少，「已用空间」跟着少 */
export function fakeBackfill(downloading: () => boolean, freed: (bytes: number) => void) {
  const controls: FakeBackfillControls = {
    phase: 'idle', done: 0, total: 0, restUntil: null, missing: { ...NONE }, local: { bytes: 1_500_000_000, files: 4_800 }, perStep: 1,
    askTools: false, asked: [],
  };
  let waiting = false;
  const state = () => ({
    phase: controls.phase, done: controls.done, total: controls.total, seconds: (controls.total - controls.done) * PER_ITEM,
    ...(controls.restUntil ? { rest_until: controls.restUntil } : {}),
    missing: downloading() ? controls.missing : NONE,
  });
  const ok = (body: unknown = state()): Reply => ({ status: 200, body });
  const choice = (body: string | undefined): Choice | null => {
    try {
      const value = JSON.parse(body ?? '') as Partial<Record<'images' | 'videos', unknown>>;
      const list = (raw: unknown) => (Array.isArray(raw) && raw.every((one) => ['x', 'bili', 'ins'].includes(one as string)) ? (raw as string[]) : null);
      const images = list(value.images);
      const videos = list(value.videos);
      return images && videos ? { images, videos } : null;
    } catch {
      return null;
    }
  };
  /** 挑中的那几样里要补的：没挑图片的不算图片，没挑视频的不算视频 */
  const wanted = ({ images, videos }: Choice): Plan => ({
    ...controls.missing, images: images.length ? controls.missing.images : 0, videos: videos.length ? controls.missing.videos : 0,
  });
  const bad = (): Reply => ({ status: 400, body: { error: 'images、videos 要写成来源编号（文字）的数组' } });

  const tick = () => {
    waiting = false;
    if (controls.phase === 'running') {
      controls.done = Math.min(controls.total, controls.done + controls.perStep);
      if (controls.done >= controls.total) Object.assign(controls, { phase: 'idle', done: 0, total: 0 });
    }
    go();
  };
  /** 在补的走下一步；在歇的隔一会儿看一眼（不往前走），检查把 phase 从 resting 摆回 running 就接着补（防：摆回来以后再也补不完） */
  const go = () => {
    if (waiting || (controls.phase !== 'running' && controls.phase !== 'resting')) return;
    waiting = true;
    if (controls.phase === 'resting') setTimeout(tick, 100);
    else later('backfill', tick);
  };

  const plan: Route = (body) => {
    const asked = choice(body);
    if (!asked) return bad();
    controls.asked.push({ path: BACKFILL_PLAN_PATH, ...asked });
    return ok(wanted(asked));
  };
  const start: Route = (body) => {
    const asked = choice(body);
    if (!asked) return bad();
    const tools = (JSON.parse(body ?? '{}') as { tools?: unknown }).tools === true;
    controls.asked.push({ path: BACKFILL_START_PATH, ...asked, ...(tools && { tools }) });
    if (controls.askTools && !tools) return { status: YOUTUBE_TOOLS_NEED_STATUS, body: { error: BILI_TOOLS_NEED } };
    controls.askTools = false;
    const { images, videos } = wanted(asked);
    const adding = images + videos;
    if (adding) {
      if (controls.phase === 'idle') Object.assign(controls, { done: 0, total: 0 });
      controls.total += adding;
      const { missing } = controls;
      const left = { images: missing.images - images, videos: missing.videos - videos };
      controls.missing = left.images + left.videos ? { ...missing, ...left } : { ...NONE };
      Object.assign(controls, { phase: 'running', restUntil: null });
      go();
    }
    return ok();
  };
  const pause: Route = (body) => {
    let paused: unknown;
    try {
      paused = (JSON.parse(body ?? '') as { paused?: unknown }).paused;
    } catch {
      paused = undefined;
    }
    if (typeof paused !== 'boolean') return { status: 400, body: { error: 'paused 要写成 true 或者 false' } };
    if (controls.phase === 'idle') return ok();
    Object.assign(controls, { phase: paused ? 'paused' : 'running', restUntil: null });
    if (!paused) go();
    return ok();
  };
  const local: Route = (body) => {
    const asked = choice(body);
    if (!asked) return bad();
    controls.asked.push({ path: LOCAL_MEDIA_PATH, ...asked });
    return ok(controls.local);
  };
  const remove: Route = (body) => {
    const asked = choice(body);
    if (!asked) return bad();
    // 和后台一样：singles 不写是留着，写了得是 true 或 false
    const singles = (JSON.parse(body ?? '{}') as { singles?: unknown }).singles;
    if (singles !== undefined && typeof singles !== 'boolean') return { status: 400, body: { error: 'singles 要写成 true 或者 false，或者不写' } };
    controls.asked.push({ path: LOCAL_MEDIA_REMOVE_PATH, ...asked, ...(singles !== undefined && { singles }) });
    const { bytes, files, singles: kept } = controls.local;
    const gone = singles && kept ? { bytes: bytes + kept.bytes, files: files + kept.files } : { bytes, files };
    controls.local = singles || !kept ? { bytes: 0, files: 0 } : { bytes: 0, files: 0, singles: kept };
    freed(gone.bytes);
    return ok(gone);
  };

  const routes: Record<string, Record<string, Route>> = {
    [BACKFILL_PATH]: { GET: () => ok() },
    [BACKFILL_PLAN_PATH]: { POST: plan },
    [BACKFILL_START_PATH]: { POST: start },
    [BACKFILL_PAUSE_PATH]: { POST: pause },
    [LOCAL_MEDIA_PATH]: { POST: local },
    [LOCAL_MEDIA_REMOVE_PATH]: { POST: remove },
  };
  return { controls, routes };
}
