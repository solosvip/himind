// 从备份还原那几条的格式（第 1 段第 30 张工单）：后台照样例写的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseChecked, parseRestore, RESTORE_PATHS, restoreBody } from './restoreProtocol';
import { createShell, type Transport } from './shell';

describe('从备份还原', () => {
  test('后台回的还原到哪了读得懂：字段名换成网页的写法、时间换成 Date；没写的是 null；哪一步不认识、数不对就整个不认', () => {
    expect(parseRestore(samples.restore)).toEqual({
      phase: 'files', blocked: null, snapshotTime: new Date('2026-11-19T02:00:00Z'), done: 1234, total: 3456, paused: false,
      message: '找不到 /Volumes/T7/himind备份：外接硬盘未连接，连接后将继续下载', mismatched: null, fraction: null,
    });
    expect(parseRestore({ phase: 'database', done: 0, total: 0, paused: false, fraction: 0.5 })?.fraction).toBe(0.5);
    expect(parseRestore({ ...samples.restore, phase: 'copying' })).toBeNull();
    expect(parseRestore({ ...samples.restore, done: -1 })).toBeNull();
    expect(parseRestore({ phase: 'database', done: 0, total: 0, paused: false, fraction: 2 })).toBeNull();
  });

  test('找一找的结果：找到了要说是什么时候的，没找到要说为什么（防：「找到了」却不知道是哪一份）', () => {
    expect(parseChecked(samples.restoreChecked)).toEqual({
      ok: true, message: null, field: null, time: new Date('2026-11-19T02:00:00Z'), files: 3456, bytes: 1288490188,
      macs: [
        { library: '1f2e3d4c5b6a7980', name: 'MacBook Pro', time: new Date('2026-11-19T02:00:00Z'), files: 3456, bytes: 1288490188 },
        { library: '', name: null, time: new Date('2026-11-18T02:00:00Z'), files: 2101, bytes: 734003200 },
      ],
    });
    expect(parseChecked({ ...samples.restoreChecked, macs: undefined })?.macs, '只有一个资料库的不写').toBeNull();
    expect(parseChecked({ ...samples.restoreChecked, macs: [{ name: 'Mac mini' }] }), '一项读不懂就整个读不懂').toBeNull();
    expect(parseChecked({ ok: false, message: '备份密码错误', field: 'backup_password' })).toMatchObject({ ok: false, field: 'backup_password', time: null });
    expect(parseChecked({ ok: true })).toBeNull();
    expect(parseChecked({ ok: false })).toBeNull();
  });

  test('送的正文：备份在哪那几项加备份密码；服务器、对象存储不送名字（后台多一项都不收）', () => {
    expect(restoreBody({ kind: 'folder', path: '/Volumes/T7' }, 'pw')).toEqual({ kind: 'folder', path: '/Volumes/T7', backup_password: 'pw' });
    expect(restoreBody({ kind: 'folder', path: '/Volumes/T7' }, 'pw', ''), '挑了升级前那份（编号是空的）也送')
      .toEqual({ kind: 'folder', path: '/Volumes/T7', backup_password: 'pw', library: '' });
    const server = restoreBody({ kind: 'sftp', name: '家里的 NAS', host: 'nas.local', port: '22', user: 'alice', login: 'key', password: '', folder: 'himind' }, 'pw');
    expect(Object.keys(server)).toEqual(['kind', 'host', 'port', 'user', 'login', 'folder', 'backup_password']);
  });

  test('网页发的和样例一样：要还原到哪了、找一找、开始、暂停（编号是发的第几条，不比）', () => {
    const sent: object[] = [];
    const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
    const shell = createShell(transport);
    void shell.backup.restore.state();
    void shell.backup.restore.check({ kind: 'folder', path: '/Volumes/T7' }, 'correct horse battery');
    void shell.backup.restore.start({ kind: 'sftp', name: '', host: 'nas.local', port: '22', user: 'alice', login: 'key', password: '', folder: 'himind' }, 'correct horse battery');
    void shell.backup.restore.pause(true);
    const web = samples.webToShell;
    const mine = sent.slice(-4);
    (['requestRestore', 'checkRestore', 'startRestore', 'pauseRestore'] as const).forEach((name, index) => expect({ ...mine[index], id: web[name].id }).toEqual(web[name]));
    expect(RESTORE_PATHS).toContain(web.startRestore.path);
  });
});
