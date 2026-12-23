// 备份那几条的格式（第 1 段第 27、28、29、30 张工单）：后台照样例写的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { BACKUP_PATHS, parseBackup, parseHistory, parsePicked, parseTested, remoteBody, STANDARD_SCHEDULE, type BucketFields, type ServerFields } from './backupProtocol';
import { createShell, type Transport } from './shell';

describe('备份', () => {
  test('后台回的读得懂：字段名换成网页的写法、时间换成 Date；没写的是 null', () => {
    expect(parseBackup(samples.backup)).toEqual({
      password: true,
      destinations: [
        {
          id: 'a1b2c3d4', kind: 'folder', name: 'T7', location: '/Volumes/T7/himind备份', reachable: true, lastAt: new Date('2026-11-19T02:00:00Z'), lastResult: 'ok',
          lastMessage: null, lastAdded: 4404019, lastFiles: 23, lastOkAt: new Date('2026-11-19T02:00:00Z'), stale: false,
          drill: { at: new Date('2026-11-19T02:00:00Z'), ok: true, files: 20, message: null }, oldPassword: false,
          other: { name: 'MacBook Pro', at: new Date('2026-11-19T01:00:00Z') },
        },
        {
          id: 'e5f6a7b8', kind: 'folder', name: '旧硬盘', location: '/Volumes/旧硬盘/himind备份', reachable: false, lastAt: new Date('2026-11-18T02:00:00Z'), lastResult: 'failed',
          lastMessage: samples.backup.destinations[1]!.last_message, lastAdded: null, lastFiles: null, lastOkAt: null, stale: true,
          drill: { at: new Date('2026-11-18T02:00:00Z'), ok: false, files: 20, message: samples.backup.destinations[1]!.drill!.message }, oldPassword: true,
          other: null,
        },
        {
          id: 'c9d0e1f2', kind: 's3', name: '阿里云 OSS', location: '阿里云 OSS · cn-hangzhou · my-bucket/himind', reachable: true, lastAt: null, lastResult: null,
          lastMessage: null, lastAdded: null, lastFiles: null, lastOkAt: null, stale: false, drill: null, oldPassword: false, other: null,
        },
      ],
      running: { phase: 'upload', destination: 'a1b2c3d4', fraction: 0.5, secondsLeft: 12 },
      schedule: { mode: 'hours', hours: 1, hour: 12, onlyOnPower: false },
      nextAt: new Date('2026-11-19T03:00:00Z'),
      onBattery: false,
      tidy: null,
    });
    expect(parseBackup({ password: false, destinations: [] }), '老后台没送规矩：当默认的每小时').toEqual({
      password: false, destinations: [], running: null, schedule: STANDARD_SCHEDULE, nextAt: null, onBattery: false, tidy: null,
    });
  });

  test('读不懂的整个不认：结果、进度、种类写错，少了必填的', () => {
    const [first] = samples.backup.destinations;
    expect(parseBackup({ ...samples.backup, destinations: [{ ...first, last_result: 'maybe' }] })).toBeNull();
    expect(parseBackup({ ...samples.backup, destinations: [{ ...first, kind: 'ftp' }] })).toBeNull();
    expect(parseBackup({ ...samples.backup, destinations: [{ ...first, location: undefined }] })).toBeNull();
    expect(parseBackup({ ...samples.backup, running: { phase: 'upload', fraction: 2 } })).toBeNull();
    expect(parseBackup({ ...samples.backup, password: 'yes' })).toBeNull();
    expect(parseBackup({ ...samples.backup, running: { phase: 'prune', destination: 'a1b2c3d4', fraction: 0 } })?.running?.phase, '清旧版本也认').toBe('prune');
    expect(parseBackup({ ...samples.backup, schedule: { ...samples.backup.schedule, mode: 'weekly' } })).toBeNull();
    expect(parseBackup({ ...samples.backup, schedule: { ...samples.backup.schedule, hour: '3' } })).toBeNull();
    expect(parseBackup({ ...samples.backup, destinations: [{ ...first, stale: 'yes' }] })).toBeNull();
    expect(parseBackup({ ...samples.backup, next_at: 'tomorrow' })).toBeNull();
    expect(parseBackup({ ...samples.backup, running: { phase: 'drill', destination: 'a1b2c3d4', fraction: 0 } })?.running?.phase, '恢复演练也认').toBe('drill');
    expect(parseBackup({ ...samples.backup, destinations: [{ ...first, drill: { ...first!.drill, ok: 'yes' } }] })).toBeNull();
    expect(parseBackup({ ...samples.backup, destinations: [{ ...first, drill: { ...first!.drill, files: -1 } }] })).toBeNull();
    expect(parseBackup({ ...samples.backup, destinations: [{ ...first, drill: { ...first!.drill, at: '上个月' } }] })).toBeNull();
    expect(parseBackup({ ...samples.backup, destinations: [{ ...first, old_password: 'yes' }] })).toBeNull();
    expect(parseBackup({ ...samples.backup, destinations: [{ ...first, old_password: undefined }] })?.destinations[0]?.oldPassword, '老后台没送：当不是旧密码').toBe(false);
    expect(parseBackup({ ...samples.backup, running: { phase: 'password', fraction: 0 } })?.running, '换密码也认，还没轮到哪个时 destination 是 null').toMatchObject({ phase: 'password', destination: null });
    expect(parseBackup({ ...samples.backup, running: { phase: 'restore', destination: 'a1b2c3d4', fraction: 0.4 } })?.running?.phase, '从备份恢复也认（防：一认不得整个备份页读不出来）').toBe('restore');
    expect(parseBackup({ ...samples.backup, running: { phase: 'erase', destination: 'a1b2c3d4', fraction: 0.4 } })?.running?.phase, '从备份删除也认').toBe('erase');
    expect(parseBackup({ ...samples.backup, tidy: samples.tidyCounts })?.tidy?.only, '整理备份那一行（备份整理第 04 张，tidyProtocol.test.ts）').toBe(12);
  });

  test('历史版本读得懂：新的在前照原样，读不出来的文件数、大小是 null；有一份读不懂整个不认', () => {
    expect(parseHistory(samples.backupHistory)).toEqual([
      { id: '4f9a2c1e', time: new Date('2026-11-19T02:00:00Z'), files: 3456, bytes: 1288490188 },
      { id: 'b7d3e8f0', time: new Date('2026-11-18T02:00:00Z'), files: null, bytes: null },
    ]);
    expect(parseHistory({ versions: [{ id: 'x', time: '昨天' }] })).toBeNull();
    expect(parseHistory({})).toBeNull();
  });

  test('测试连接的结果读得懂：没写 field 是 null；ok、message 写错的不认', () => {
    expect(parseTested(samples.backupTested)).toEqual({ ok: false, message: 'AccessKey Secret 无效：与 AccessKey ID 不匹配', field: 'secret' });
    expect(parseTested({ ok: true, message: '已连接' })).toEqual({ ok: true, message: '已连接', field: null });
    expect(parseTested({ ok: 'yes', message: '已连接' })).toBeNull();
    expect(parseTested({ ok: false, message: '' })).toBeNull();
  });

  test('送服务器、对象存储时每种只送它要的几项（后台多一项都不收）：用钥匙登录不送密码，阿里云不送地址，名字没填不送', () => {
    const server: ServerFields = { kind: 'sftp', name: '', host: 'nas.local', port: '22', user: 'alice', login: 'key', password: '没用的', folder: 'himind' };
    expect(Object.keys(remoteBody(server))).toEqual(['kind', 'host', 'port', 'user', 'login', 'folder']);
    expect(remoteBody({ ...server, login: 'password', name: '家里的 NAS' })).toMatchObject({ password: '没用的', name: '家里的 NAS' });
    const bucket: BucketFields = { kind: 's3', name: '', provider: 'aliyun', region: 'cn-hangzhou', endpoint: 'https://别处', bucket: 'b', folder: 'himind', key_id: 'id', secret: 's' };
    expect(Object.keys(remoteBody(bucket))).toEqual(['kind', 'provider', 'region', 'bucket', 'folder', 'key_id', 'secret']);
    expect(remoteBody({ ...bucket, provider: 'other' }).endpoint).toBe('https://别处');
  });

  test('外框回的选好的文件夹：完整路径，点了取消是 null；别的不认', () => {
    expect(parsePicked(samples.pickedFolder)).toEqual({ path: '/Volumes/T7' });
    expect(parsePicked({ path: null })).toEqual({ path: null });
    expect(parsePicked({ path: '相对/路径' })).toBeNull();
    expect(parsePicked({})).toBeNull();
  });

  test('网页发的和样例一样：要现在怎样、设密码、选文件夹、加文件夹、移除、立即备份、测试连接、加服务器或对象存储、改规矩、要历史版本（编号是发的第几条，不比）', () => {
    const sent: object[] = [];
    const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
    const shell = createShell(transport);
    void shell.backup.state();
    void shell.backup.setPassword('correct horse battery');
    void shell.backup.pickFolder();
    void shell.backup.addFolder('/Volumes/T7', 'T7');
    void shell.backup.remove('e5f6a7b8');
    void shell.backup.run();
    void shell.backup.test({ kind: 'sftp', name: '', host: 'nas.local', port: '22', user: 'alice', login: 'key', password: '', folder: 'himind' });
    void shell.backup.addRemote({
      kind: 's3', name: '阿里云 OSS', provider: 'aliyun', region: 'cn-hangzhou', endpoint: '', bucket: 'my-bucket', folder: 'himind', key_id: 'LTAI5tFakeKeyId', secret: 'fake-secret',
    });
    void shell.backup.setSchedule({ mode: 'daily', hours: 1, hour: 3, onlyOnPower: true });
    void shell.backup.history('a1b2c3d4');
    void shell.backup.drill('a1b2c3d4');
    void shell.backup.changePassword('correct horse battery', 'brand new horse staple');
    const web = samples.webToShell;
    const mine = sent.slice(-12);
    const names = [
      'requestBackup', 'setBackupPassword', 'pickFolder', 'addBackupFolder', 'removeBackupFolder', 'runBackup', 'testBackupRemote', 'addBackupRemote', 'setBackupSchedule',
      'requestBackupHistory', 'drillBackup', 'changeBackupPassword',
    ] as const;
    names.forEach((name, index) => expect({ ...mine[index], id: web[name].id }).toEqual(web[name]));
    expect(BACKUP_PATHS).toContain(web.addBackupFolder.path);
  });
});
