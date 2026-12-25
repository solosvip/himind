// 单独下载、删除那几条的格式（下载与导出第 03 张）：后台照样例写的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { MEDIA_FILE_PATHS, parseMediaFiles, parseRemovedFiles } from './mediaFilesProtocol';
import { createShell, type Transport } from './shell';
import { undoable } from './trashProtocol';

describe('单独下载和删除', () => {
  test('后台回的这几条现在怎样、删掉了几个读得懂；少一样、数不对就整个不认', () => {
    expect(parseMediaFiles(samples.mediaState)).toEqual({
      images: { done: 3, waiting: 0, failed: 1, remote: 2, gone: 0, exportOnly: 0 },
      videos: { done: 0, waiting: 1, failed: 0, remote: 1, gone: 1, exportOnly: 2 },
      converter: true,
      reason: '无法连接网络',
    });
    const { reason: ___, ...noReason } = samples.mediaState;
    expect(parseMediaFiles(noReason), '没有没下成的不写原因').not.toHaveProperty('reason');
    expect(parseMediaFiles({ ...samples.mediaState, reason: 1 })).toBeNull();
    const { converter: __, ...noYouTube } = samples.mediaState;
    expect(parseMediaFiles(noYouTube), '后台没说能不能转格式（没有 YouTube 视频）也读得懂').not.toHaveProperty('converter');
    expect(parseMediaFiles({ ...samples.mediaState, converter: 'yes' }), '防：写得不对也当能转').toBeNull();
    expect(parseMediaFiles({ images: samples.mediaState.images })).toBeNull();
    const { export_only: _, ...older } = samples.mediaState.videos;
    expect(parseMediaFiles({ ...samples.mediaState, videos: older }), '防：少了导出时才下的那个数也当读懂了').toBeNull();
    expect(parseMediaFiles({ ...samples.mediaState, videos: { ...samples.mediaState.videos, done: -1 } })).toBeNull();
    expect(undoable(parseRemovedFiles)(samples.mediaRemoved)).toEqual({ value: { files: 3, bytes: 4_404_019 }, undo: 12 });
    expect(undoable(parseRemovedFiles)({ files: 0, bytes: 0 })).toEqual({ value: { files: 0, bytes: 0 }, undo: null });
    expect(undoable(parseRemovedFiles)(samples.mediaRemovedExpiring), 'Instagram 的：原地址几天就失效')
      .toEqual({ value: { files: 1, bytes: 1_468_006, expires: true }, undo: 13 });
    expect(parseRemovedFiles({ files: 1.5, bytes: 0 })).toBeNull();
  });

  test('网页发的和样例一样：问几条现在怎样、下载一条、删一条里的一个文件（编号是发的第几条，不比）', () => {
    const sent: object[] = [];
    const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
    const shell = createShell(transport);
    void shell.mediaFiles.state({ ids: [7, 8] });
    void shell.mediaFiles.download({ ids: [7] });
    void shell.mediaFiles.remove({ ids: [7], file: '2.jpg' });
    const web = samples.webToShell;
    const mine = sent.slice(-3);
    (['requestMediaState', 'downloadMedia', 'removeMedia'] as const).forEach((name, index) => {
      expect({ ...mine[index], id: web[name].id }).toEqual(web[name]);
      expect(MEDIA_FILE_PATHS).toContain(web[name].path);
    });
    // 答应了先下视频下载工具的带上 tools（哔哩哔哩这条线第 06 张）
    void shell.mediaFiles.download({ ids: [7], file: '1.mp4' }, true);
    expect({ ...sent.at(-1), id: web.downloadBiliTools.id }).toEqual(web.downloadBiliTools);
  });
});
