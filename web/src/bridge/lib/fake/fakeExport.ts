// 假外框里的导出整条收藏（媒体下载第 04 张，照后台 app/Sources/Agent/Export/Exporter.swift 的样子回）：记在内存里，刷新复原。
// 检查经 window.__fakeShell.settings.exports 摆布：导出放哪（place，下载与导出）照真外框——不问的照设置里的文件夹，在 gone 里的算找不到、
// 退回「下载」；问的、设置里点「其他文件夹」的弹面板（记进 panels：为什么、从哪打开），回 pick 摆的那个（null 是点了取消）；给出去的记进 placed。
// 开始时 reject 摆了就照它的原话拒收；
// 开始以后每隔 step 毫秒导好一条（导成「<选的文件夹>/收藏 <编号>」，每条 missingEach 个没拿到；failing 里的编号记成没导成）；
// 导一个视频的（format 是 video）导成「<选的文件夹>/<名字>.mp4」，这个文件夹里导过同名的加「 2」；videoFailure 摆了就照它记成没导成；
// held 是 true 时停在那里不往下走，改回 false 接着走；holdAt 写了数，过到第几条就停在那里（看进度时用，不用赶时间）。取消了停下、导好的留着。在访达里显示过哪些记在 revealed。
// 导 YouTube 视频（YouTube这条线第 09 张）：askTools 是 true 时（工具没下好）没带 tools 回 412、不开始，带了就开始、以后不再问；
// downloading 摆了，导的时候回话里带着它（在下什么、到几成）。挑了几 p（第 10 张）的记在 started 的 lines 里。
import { EXPORT_CANCEL_PATH, EXPORT_FORMATS, EXPORT_PATH, EXPORT_START_PATH } from '../exportProtocol';
import type { ExportPurpose, ExportState, ExportStep, ExportVideo } from '../exportProtocol';
import { YOUTUBE_TOOLS_NEED_STATUS } from '../youtubeToolsProtocol';
import { FAKE_DOWNLOADS } from './fakeSaves';

export interface FakeExportControls {
  state: ExportState;
  /** 弹了选导出到哪的面板时选哪个文件夹（null 是点了取消） */
  pick: string | null;
  /** 不在了的文件夹（移动硬盘拔了） */
  gone: string[];
  /** 弹过的面板：为什么导、从哪个文件夹打开 */
  panels: { purpose: ExportPurpose; from: string }[];
  /** 给过网页的导出文件夹：往里存图、在访达里显示导好的只认这些 */
  placed: string[];
  /** 开始时后台回这句错（null 是照常开始） */
  reject: string | null;
  step: number;
  held: boolean;
  holdAt: number | null;
  missingEach: number;
  failing: number[];
  /** 导视频时记成没导成的原因（null 是照常导好） */
  videoFailure: string | null;
  /** YouTube 工具没下好：开始时没带 tools 的回 412 */
  askTools: boolean;
  /** 导的时候回话里带的在下什么、到几成（null 是不带） */
  downloading: ExportStep | null;
  /** 叫过导哪几条、导成什么（导视频的带着哪个视频、哪一档、什么名字；答应了先下工具的带 tools） */
  started: { ids: number[]; format: string; folder: string; video?: ExportVideo; tools?: true; lines?: number }[];
  revealed: string[];
}

type Reply = { status: number; body: unknown };

/** 后台说要先下工具的那句（照 YouTubeToolsAPI.needForExport） */
export const FAKE_EXPORT_TOOLS_NEED = '导出 YouTube 视频要先下载 YouTube 工具（约 80 MB），只下这一次，以后 himind 自己更新';

export function fakeExport() {
  const controls: FakeExportControls = {
    state: { phase: 'idle', format: null, folder: null, total: 0, done: 0, missing: 0, saved: [], failures: [], step: null },
    pick: '/Users/me/Desktop/导出', gone: [], panels: [], placed: [],
    reject: null, step: 300, held: false, holdAt: null, missingEach: 0, failing: [], videoFailure: null,
    askTools: false, downloading: null, started: [], revealed: [],
  };
  let timer: ReturnType<typeof setTimeout> | null = null;
  let ids: number[] = [];
  let video: ExportVideo | undefined;
  /** 导好过的视频（重名加「 2」照它算） */
  const videos = new Set<string>();
  const wire = (): Reply => {
    const { format, folder, step: _, ...rest } = controls.state;
    const step = rest.phase === 'running' ? controls.downloading : null;
    return { status: 200, body: { ...rest, ...(format ? { format } : {}), ...(folder ? { folder } : {}), ...(step ? { step } : {}) } };
  };
  const no = (status: number, error: string): Reply => ({ status, body: { error } });

  function tick() {
    timer = null;
    const state = controls.state;
    if (state.phase !== 'running') return;
    if (!controls.held && (controls.holdAt === null || state.done < controls.holdAt)) {
      const id = ids[state.done];
      if (video && controls.videoFailure) state.failures.push(controls.videoFailure);
      else if (video) state.saved.push(videoFile(`${state.folder}/${video.name}`));
      else if (id !== undefined && controls.failing.includes(id)) state.failures.push(`第 ${id} 条收藏不存在`);
      else if (id !== undefined) {
        state.saved.push(`${state.folder}/收藏 ${id}`);
        state.missing += controls.missingEach;
      }
      state.done += 1;
      if (state.done >= state.total) state.phase = 'done';
    }
    if (state.phase === 'running') timer = setTimeout(tick, controls.step);
  }

  function videoFile(base: string) {
    let number = 1;
    while (videos.has(number === 1 ? `${base}.mp4` : `${base} ${number}.mp4`)) number += 1;
    const path = number === 1 ? `${base}.mp4` : `${base} ${number}.mp4`;
    videos.add(path);
    return path;
  }

  function start(body: string | undefined): Reply {
    if (controls.state.phase === 'running') return no(409, '已有导出正在进行，请等待其完成或取消后再试');
    let fields: { ids?: unknown; format?: unknown; folder?: unknown; video?: ExportVideo; tools?: unknown; lines?: unknown };
    try {
      fields = JSON.parse(body ?? '');
    } catch {
      return no(400, '正文不是合法的 JSON');
    }
    const format = EXPORT_FORMATS.find((one) => one === fields.format);
    if (!Array.isArray(fields.ids) || !fields.ids.length || !format || typeof fields.folder !== 'string') return no(400, '正文要写 ids、format、folder');
    if (format === 'video' && (fields.ids.length !== 1 || !fields.video?.name)) return no(400, '导出视频时 ids 只写一条，video 写哪个视频、哪一档、导成什么名字');
    if (controls.reject) return no(400, controls.reject);
    const tools = fields.tools === true;
    if (controls.askTools && !tools) return no(YOUTUBE_TOOLS_NEED_STATUS, FAKE_EXPORT_TOOLS_NEED);
    controls.askTools = false;
    ids = fields.ids as number[];
    video = format === 'video' ? fields.video : undefined;
    const lines = typeof fields.lines === 'number' ? fields.lines : undefined;
    const extra = { ...(video ? { video } : {}), ...(tools ? { tools: true as const } : {}), ...(lines ? { lines } : {}) };
    controls.started.push({ ids, format, folder: fields.folder, ...extra });
    controls.state = { phase: 'running', format, folder: fields.folder, total: ids.length, done: 0, missing: 0, saved: [], failures: [], step: null };
    if (timer) clearTimeout(timer);
    timer = setTimeout(tick, controls.step);
    return wire();
  }

  function cancel(): Reply {
    if (controls.state.phase !== 'running') return no(409, '当前没有正在进行的导出');
    controls.state.phase = 'cancelled';
    if (timer) clearTimeout(timer);
    timer = null;
    return wire();
  }

  return {
    controls,
    routes: {
      [EXPORT_PATH]: { GET: wire },
      [EXPORT_START_PATH]: { POST: start },
      [EXPORT_CANCEL_PATH]: { POST: cancel },
    } as Record<string, Record<string, (body: string | undefined) => Reply>>,
    /** 导出放哪：外框自己的事 */
    place(how: { for: ExportPurpose; ask: boolean; folder: string }): Reply {
      const found = how.folder && !controls.gone.includes(how.folder) ? how.folder : null;
      const asking = how.ask || how.for === 'setting';
      if (asking) controls.panels.push({ purpose: how.for, from: found ?? FAKE_DOWNLOADS });
      if (asking && controls.pick === null) return { status: 200, body: { path: null } };
      const path = asking ? (controls.pick as string) : (found ?? FAKE_DOWNLOADS);
      controls.placed.push(path);
      return { status: 200, body: { path, downloads: path === FAKE_DOWNLOADS, fell_back: !asking && !!how.folder && !found } };
    },
    /** 在访达里显示导好的：和真外框一样只认给过的文件夹、正在导的那批的文件夹里面的 */
    reveal(path: string): Reply {
      const folders = [...controls.placed, ...controls.started.map(({ folder }) => folder)];
      const inside = folders.some((folder) => path === folder || path.startsWith(`${folder}/`));
      if (!inside) return no(404, '导出的文件夹不存在，可能已被移动或删除');
      controls.revealed.push(path);
      return { status: 200, body: { path } };
    },
  };
}
