// 导出整条收藏那几条的格式（媒体下载第 04 张）：后台照样例写的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { EXPORT_PATHS, parseExport, parsePlaced } from './exportProtocol';
import { createShell, type Transport } from './shell';

describe('导出整条收藏', () => {
  test('后台回的导到哪了读得懂：没导过时格式、文件夹是 null；哪一步、哪种导法不认识，数不对，路径不对就整个不认', () => {
    expect(parseExport(samples.export)).toEqual({
      phase: 'running', format: 'markdown', folder: '/Users/someone/导出 收藏', total: 3, done: 1, missing: 2,
      saved: ['/Users/someone/导出 收藏/2026-11-20 小明 一条推文'], failures: [], step: null,
    });
    expect(parseExport({ phase: 'idle', total: 0, done: 0, missing: 0, saved: [], failures: [] })).toMatchObject({ phase: 'idle', format: null, folder: null });
    expect(parseExport({ ...samples.export, phase: 'paused' })).toBeNull();
    expect(parseExport({ ...samples.export, format: 'pdf' })).toBeNull();
    expect(parseExport({ ...samples.export, missing: -1 })).toBeNull();
    expect(parseExport({ ...samples.export, folder: '导出' })).toBeNull();
    expect(parseExport({ ...samples.export, saved: [3] })).toBeNull();
    expect(parseExport({ ...samples.export, failures: undefined })).toBeNull();
  });

  test('外框回的导出放哪读得懂：是不是「下载」、退回了没有；点了取消是 null；写得不对整个不认', () => {
    expect(parsePlaced(samples.placed)).toEqual({ place: { path: '/Users/me/Downloads', downloads: true, fellBack: true } });
    expect(parsePlaced({ path: null })).toEqual({ place: null });
    expect(parsePlaced({ ...samples.placed, path: 'Downloads' })).toBeNull();
    expect(parsePlaced({ ...samples.placed, downloads: undefined })).toBeNull();
    expect(parsePlaced({ ...samples.placed, fell_back: 'no' })).toBeNull();
  });

  test('网页发的和样例一样：导出放哪、要导到哪了、开始、取消、在访达里显示导好的、导出一张图到那里（编号是发的第几条，不比）', () => {
    const sent: object[] = [];
    const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
    const shell = createShell(transport);
    void shell.exports.place({ purpose: 'items', ask: true, folder: '/Users/someone/导出 收藏' });
    void shell.exports.state();
    void shell.exports.start([7, 9], 'markdown', '/Users/someone/导出 收藏');
    void shell.exports.cancel();
    void shell.exports.reveal('/Users/someone/导出 收藏/2026-11-20 小明 一条推文');
    void shell.saveImage('himind://files/item/7/1.webp?v=2026-11-10T010000000Z', 'webp', '@amu_tools 2026-10-22 1', '/Users/someone/导出 收藏');
    const web = samples.webToShell;
    const mine = sent.slice(-6);
    (['placeExport', 'requestExport', 'startExport', 'cancelExport', 'revealExported', 'saveInto'] as const).forEach((name, index) =>
      expect({ ...mine[index], id: web[name].id }).toEqual(web[name]),
    );
    expect(EXPORT_PATHS).toContain(web.startExport.path);
  });

  test('导出一个视频的一档（下载与导出第 04 张）：发的和样例一样；后台回的 video 读得懂', () => {
    const sent: object[] = [];
    const shell = createShell({ post: (message) => sent.push(message), listen: () => {} });
    void shell.exports.start([7], 'video', '/Users/someone/导出 收藏', { file: '2.mp4', lines: 1080, name: '@amu_tools 2026-10-22' });
    const web = samples.webToShell.startExportVideo;
    expect({ ...sent.at(-1), id: web.id }).toEqual(web);
    expect(parseExport({ ...samples.export, format: 'video' })).toMatchObject({ format: 'video' });
  });

  test('导出 YouTube 视频（YouTube这条线第 09 张）：现下到几成读得懂、写得不对整个不认；答应先下工具的那条和样例一样；后台说要先下工具认成 tools', async () => {
    expect(parseExport(samples.exportStep)).toMatchObject({ format: 'media', step: { what: 'video', progress: 0.35 } });
    expect(parseExport({ ...samples.exportStep, step: { what: 'audio', progress: 0.35 } })).toBeNull();
    expect(parseExport({ ...samples.exportStep, step: { what: 'tools', progress: 1.5 } })).toBeNull();
    const sent: { id: number }[] = [];
    let receive: (raw: unknown) => void = () => {};
    const shell = createShell({ post: (message) => sent.push(message as { id: number }), listen: (handler) => void (receive = handler) });
    void shell.exports.start([7], 'media', '/Users/someone/导出 收藏', undefined, true);
    const web = samples.webToShell.startExportTools;
    expect({ ...sent.at(-1), id: web.id }).toEqual(web);

    const need = shell.exports.start([7], 'media', '/Users/someone/导出 收藏');
    receive({ type: 'response', id: sent.at(-1)!.id, status: 412, body: { status: 'rejected', error: '导出 YouTube 视频要先下载 YouTube 工具' } });
    expect(await need).toEqual({ ok: false, reason: 'tools', message: '导出 YouTube 视频要先下载 YouTube 工具' });
    expect(sent.at(-1)).toMatchObject({ body: JSON.stringify({ ids: [7], format: 'media', folder: '/Users/someone/导出 收藏' }) });
  });

  test('导出 YouTube 视频挑几 p（YouTube这条线第 10 张）：转到几成读得懂；挑了 2160p 的那条和样例一样', () => {
    expect(parseExport(samples.exportConvertStep)).toMatchObject({ format: 'media', step: { what: 'convert', progress: 0.6 } });
    const sent: { id: number }[] = [];
    const shell = createShell({ post: (message) => sent.push(message as { id: number }), listen: () => {} });
    void shell.exports.start([7], 'media', '/Users/someone/导出 收藏', undefined, false, 2160);
    const web = samples.webToShell.startExportLines;
    expect({ ...sent.at(-1), id: web.id }).toEqual(web);
  });
});
