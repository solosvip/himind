// 假外框里的备份（第 1 段第 27 张工单，照后台 app/Sources/Agent/Backup/Backups.swift 的样子回）：都记在内存里，刷新复原。
// 设密码只能一次、至少 8 个字；加文件夹先等 settle 毫秒（真后台要在那里建好备份）；立即备份先拍快照、再一个个目的地慢慢传完，连着的记成功、拔了的记失败。
// 选文件夹不弹面板：回 pick 摆的那个（null 是点了取消）。检查经 window.__fakeShell.backup 摆布。
// 服务器、对象存储（第 28 张）：测试连接回 tested 摆的那个（不摆是「连上了：那里还没有备份」）；添加时 tested 摆的是不通的就照它的原话拒收，通的照后台的样子记下。
// 自动备份（第 29 张）：规矩照存照回（hours 只收 1、2、3、6、12，hour 只收 0～23）；next_at、on_battery 照摆的回；每备份成一回在 versions 里多一份，
// 历史版本照它回（新的在前），historyReject、scheduleReject 摆了就照它的原话拒收。
// 从备份还原（第 30 张）在 fakeRestore.ts，经 restore 摆布；还原期间立即备份回 409，拿回的数据库换上以后备份密码、T7 跟着回来。
// 改备份密码（第 30 张）：旧密码对得上 sent 才改；连着的等 passwordWait 毫秒换好，没连着的记成还是旧密码，下回备份时连着就先换。
// 另一台 Mac（备份整理第 02、11 张）：多存了哪几条照 extra 回（extraReject 摆了就照它的原话拒收，先等 extraWait 毫秒）；答已不用、带 merge 的，
// 把 extra 记成整理备份里选了恢复的整条收藏，照整理备份的样子一条条取回。
// 恢复演练（第 30 张）：点了先回正在演练，等 drillWait 毫秒记下结果（drillFail 摆了就照它的原话记成没通过；drillReject 摆了就照它的原话拒收）；不做每月自动的那一回。
import {
  BACKUP_ADD_PATH,
  BACKUP_CHANGE_PASSWORD_PATH,
  BACKUP_DRILL_PATH,
  BACKUP_FOLDER,
  BACKUP_HISTORY_PATH,
  BACKUP_MACS_PATH,
  BACKUP_PASSWORD_PATH,
  BACKUP_PATH,
  BACKUP_PATHS,
  BACKUP_REMOVE_PATH,
  BACKUP_RUN_PATH,
  BACKUP_SCHEDULE_PATH,
  BACKUP_TEST_PATH,
  EVERY_HOURS,
  MIN_PASSWORD,
  REMOTE_FOLDER,
} from '../backupProtocol';
import { BACKUP_MACS_EXTRA_PATH, MAC_EXTRA_TITLES } from '../macsProtocol';
import { RESTORE_PATHS } from '../restoreProtocol';
import { fakeRestore, type FakeRestoreControls } from './fakeRestore';
import { fakeTidy, TIDY_PATHS, type FakeTidyControls } from './fakeTidy';

/** 照后台回的样子写的一个目的地（字段名带下划线） */
export interface FakeDestination {
  id: string;
  kind: 'folder' | 'sftp' | 's3';
  name: string;
  location: string;
  reachable: boolean;
  last_at?: string;
  last_result?: 'ok' | 'partial' | 'failed';
  last_message?: string;
  last_added?: number;
  last_files?: number;
  last_ok_at?: string;
  stale?: boolean;
  drill?: { at: string; ok: boolean; files: number; message?: string };
  old_password?: boolean;
  /** 另一台 Mac 也在往这里写（备份整理第 02 张） */
  other?: { name: string; at: string };
}

/** 照后台回的样子写的一份历史版本 */
export interface FakeVersion {
  id: string;
  time: string;
  files?: number;
  bytes?: number;
}

export interface FakeBackupControls {
  password: boolean;
  destinations: FakeDestination[];
  running: {
    phase: 'snapshot' | 'upload' | 'prune' | 'drill' | 'password' | 'restore' | 'erase';
    destination?: string;
    fraction: number;
    seconds_left?: number;
  } | null;
  /** 点「选文件夹」时外框回哪个（null 是点了取消） */
  pick: string | null;
  /** 加文件夹要等多久、一个目的地传多久（毫秒） */
  settle: number;
  upload: number;
  /** 加文件夹时后台回这句错（null 是照常） */
  addReject: string | null;
  /** 网页送过来的密码（检查看是不是用户输的那个；真后台存进钥匙串、从不回给网页） */
  sent: string | null;
  /** 网页最后一回答的另一台 Mac 还用不用（retired、separate）、带没带 merge */
  chose: string | null;
  merged: boolean | null;
  /** 另一台多存的（新存的在前）；问它多存了哪几条时回这句错（null 是照常）、要等多久（毫秒） */
  extra: { source: string; title: string }[];
  extraReject: string | null;
  extraWait: number;
  /** 测试连接回什么（null 是连上了、那里还没有备份） */
  tested: { ok: boolean; message: string; field?: string } | null;
  /** 网页最后一回送来的服务器、对象存储那几项（检查看送的对不对） */
  remote: Record<string, unknown> | null;
  /** 什么时候自动备份（线上的写法） */
  schedule: { mode: string; hours: number; hour: number; only_on_power: boolean };
  /** 下次大约几点（ISO 时间，null 不写）、这会儿用不用电池 */
  next_at: string | null;
  on_battery: boolean;
  /** 每个目的地的历史版本（新的在前）；看历史版本时回这句错（null 是照常）、要等多久（毫秒） */
  versions: Record<string, FakeVersion[]>;
  historyReject: string | null;
  historyWait: number;
  /** 改规矩时后台回这句错（null 是照常） */
  scheduleReject: string | null;
  /** 恢复演练要多久（毫秒）；没通过时说的那句（null 是通过）；后台不收时回的那句（null 是照常） */
  drillWait: number;
  drillFail: string | null;
  drillReject: string | null;
  /** 一个目的地换成新密码要多久（毫秒） */
  passwordWait: number;
  /** 从备份还原 */
  restore: FakeRestoreControls;
  /** 整理备份（备份整理第 04～07 张，fakeTidy.ts） */
  tidy: FakeTidyControls;
  /** 测试连接、添加、历史版本这几条路先不回，等 release 才照那时的样子回（检查先看「正在…」的样子再放，不靠几百毫秒的空当：机器一忙就看不到，待定第 04 张）；
   * 后台在做的那几步也能停：'snapshot' 拍快照、'upload' 传、'password' 换密码、'drill' 演练、'restore' 整理里的恢复、'erase' 从备份删，
   * 停在那一步开头，等 release 再往下走（待定第 115 张：拍快照只停 0.6 秒，机器挤时检查看晚了跳过去） */
  hold(path: string): void;
  release(path: string): void;
}

type Reply = { status: number; body: unknown };

/** touched：整理备份那边这几个文件夹的差异动了（详情里「从备份恢复」跟着换，fakeDetailBackup.ts） */
export function fakeBackup(hooks: { touched?(folders: readonly string[]): void } = {}) {
  const restore = fakeRestore();
  const tidy = fakeTidy({
    touched: (folders) => hooks.touched?.(folders),
    busy: () => controls.running !== null,
    running: (phase, destination, fraction = 0) => void (controls.running = phase ? { phase, ...(destination ? { destination } : {}), fraction } : null),
    backup: () => perform(),
    pass: (step, ms) => pass(step, ms),
    reachable: () => controls.destinations.find((one) => one.reachable)?.id ?? null,
    state,
  });
  const held = new Map<string, (() => void)[]>();
  const controls: FakeBackupControls = {
    password: false, destinations: [], running: null, pick: '/Volumes/T7', settle: 500, upload: 1600, addReject: null, sent: null, chose: null, merged: null,
    extra: [], extraReject: null, extraWait: 300,
    tested: null, remote: null,
    schedule: { mode: 'hours', hours: 1, hour: 12, only_on_power: false }, next_at: null, on_battery: false, versions: {}, historyReject: null, historyWait: 300, scheduleReject: null,
    drillWait: 1200, drillFail: null, drillReject: null, passwordWait: 400,
    restore: restore.controls,
    tidy: tidy.controls,
    hold(path) {
      if (!held.has(path)) held.set(path, []);
    },
    release(path) {
      const waiting = held.get(path) ?? [];
      held.delete(path);
      for (const go of waiting) go();
    },
  };
  if (restore.swapped()) {
    controls.password = true;
    const at = new Date(Date.now() - 86_400_000).toISOString();
    controls.destinations = [{ id: 'a1b2c3d4', kind: 'folder', name: 'T7', location: '/Volumes/T7/himind备份', reachable: true, last_at: at, last_ok_at: at, last_result: 'ok', last_files: 23 }];
  }
  function state() {
    return {
      password: controls.password,
      destinations: controls.destinations,
      ...(controls.running ? { running: controls.running } : {}),
      schedule: controls.schedule,
      ...(controls.next_at ? { next_at: controls.next_at } : {}),
      on_battery: controls.on_battery,
      ...(controls.tidy.absent ? {} : { tidy: tidy.counts() }),
    };
  }
  const ok = (): Reply => ({ status: 200, body: state() });
  const no = (status: number, error: string): Reply => ({ status, body: { error } });
  const wait = (ms: number) => new Promise((done) => setTimeout(done, ms));
  /** 停住了的等放行，没停住的等 ms 毫秒（真后台要连、要建的那会儿；后台在做的那几步也走这里，见 hold） */
  const pass = (path: string, ms: number) => {
    const waiting = held.get(path);
    return waiting ? new Promise<void>((go) => waiting.push(go)) : wait(ms);
  };
  const fields = (raw: string | undefined): Record<string, unknown> => {
    try {
      return JSON.parse(raw ?? '{}') as Record<string, unknown>;
    } catch {
      return {};
    }
  };

  /** 把一个目的地换成新密码：没连着的记成还是旧密码 */
  async function rekey(target: FakeDestination) {
    controls.running = { phase: 'password', destination: target.id, fraction: 0 };
    await pass('password', controls.passwordWait);
    const index = controls.destinations.findIndex((one) => one.id === target.id);
    if (index >= 0) controls.destinations[index] = { ...controls.destinations[index]!, old_password: !controls.destinations[index]!.reachable };
  }

  async function changeAll() {
    controls.running = { phase: 'password', fraction: 0 };
    for (const target of [...controls.destinations]) await rekey(target);
    controls.running = null;
  }

  /** 立即备份：拍快照，再一个个目的地传（每 1/8 的时间报一回进度）；还是旧密码、连着的先换 */
  async function perform() {
    controls.running = { phase: 'snapshot', fraction: 0 };
    await pass('snapshot', controls.upload / 4);
    for (const target of [...controls.destinations]) {
      if (target.old_password && target.reachable) await rekey(target);
      if (target.reachable) {
        for (let step = 0; step <= 8; step++) {
          controls.running = { phase: 'upload', destination: target.id, fraction: step / 8, seconds_left: Math.round(((8 - step) * controls.upload) / 8000) };
          await pass('upload', controls.upload / 8);
        }
      }
      const done = new Date().toISOString();
      const index = controls.destinations.findIndex((one) => one.id === target.id);
      if (index < 0) continue;
      controls.destinations[index] = target.reachable
        ? { ...controls.destinations[index]!, last_at: done, last_ok_at: done, stale: false, last_result: 'ok', last_added: 4_404_019, last_files: 23, last_message: undefined }
        : { ...controls.destinations[index]!, last_at: done, last_result: 'failed', last_message: `找不到 ${target.location}：外接硬盘未连接，或文件夹已被移走` };
      if (target.reachable) {
        const had = controls.versions[target.id] ?? [];
        controls.versions[target.id] = [{ id: Math.random().toString(16).slice(2, 10).padEnd(8, '0'), time: done, files: 3456, bytes: 1_288_490_188 }, ...had];
      }
    }
    controls.running = null;
  }

  /** 恢复演练：等一会儿，照 drillFail 记下通过没有（还原 20 个文件来对） */
  async function performDrill(id: string) {
    controls.running = { phase: 'drill', destination: id, fraction: 0 };
    await pass('drill', controls.drillWait);
    const index = controls.destinations.findIndex((one) => one.id === id);
    const at = new Date().toISOString();
    if (index >= 0) {
      controls.destinations[index] = {
        ...controls.destinations[index]!,
        drill: controls.drillFail ? { at, ok: false, files: 20, message: controls.drillFail } : { at, ok: true, files: 20 },
      };
    }
    controls.running = null;
  }

  /** 照后台 BackupRemote.location、defaultName 写的在哪、不填名字叫什么 */
  function placeOf(body: Record<string, unknown>): { location: string; name: string } {
    const text = (name: string) => (typeof body[name] === 'string' ? (body[name] as string).trim() : '');
    const folder = text('folder') || REMOTE_FOLDER;
    if (body.kind === 'sftp') {
      const port = text('port') || '22';
      return { location: `${text('user')}@${text('host')}:${folder}${port === '22' ? '' : `（端口 ${port}）`}`, name: text('host') };
    }
    const at = `${text('bucket')}/${folder}`;
    if (body.provider === 'aliyun') return { location: `阿里云 OSS · ${text('region')} · ${at}`, name: '阿里云 OSS' };
    if (body.provider === 'tencent') return { location: `腾讯云 COS · ${text('region')} · ${at}`, name: '腾讯云 COS' };
    const host = text('endpoint').replace(/^[a-z]+:\/\//, '').split(/[/:]/)[0] ?? 'S3';
    return { location: `${host} · ${at}`, name: host };
  }

  async function extra(path: string): Promise<Reply> {
    await pass(path, controls.extraWait);
    const other = controls.destinations.find((one) => one.other)?.other;
    if (!other) return no(404, '没有别的 Mac 在备份到这里');
    if (controls.extraReject) return no(502, controls.extraReject);
    return { status: 200, body: { name: other.name, count: controls.extra.length, items: controls.extra.slice(0, MAC_EXTRA_TITLES) } };
  }

  /** 并进这台：照后台记成整理备份里选了恢复的整条收藏，接着取回 */
  function merge(at: string) {
    const places = controls.destinations.filter((one) => one.reachable).map((one) => one.id);
    const items = controls.extra.map((one, index) => ({
      kind: 'only' as const, folder: `收藏/${one.source}/并入-${index}`, source: one.source, title: one.title, images: 0, videos: 0,
      whole: true, at, lost: false, places, choice: 'restore' as const,
    }));
    controls.tidy.items.push(...items);
    controls.tidy.kick();
  }

  async function answer(method: string, path: string, raw: string | undefined, query = new URLSearchParams()): Promise<Reply> {
    if (RESTORE_PATHS.includes(path)) return restore.answer(method, path, fields(raw));
    if (TIDY_PATHS.includes(path)) return tidy.answer(method, path, raw, query);
    if (path === BACKUP_PATH) return method === 'GET' ? ok() : no(405, `${path} 不收 ${method}`);
    if (path === BACKUP_MACS_EXTRA_PATH) return method === 'GET' ? extra(path) : no(405, `${path} 不收 ${method}`);
    if (method !== 'POST') return no(405, `${path} 不收 ${method}`);
    const body = fields(raw);
    if (path === BACKUP_PASSWORD_PATH) {
      if (controls.password) return no(409, '已设置备份密码');
      if (typeof body.password !== 'string' || body.password.length < MIN_PASSWORD) return no(400, `备份密码至少 ${MIN_PASSWORD} 个字`);
      controls.sent = body.password;
      controls.password = true;
      return ok();
    }
    if (path === BACKUP_CHANGE_PASSWORD_PATH) {
      if (controls.running) return no(409, controls.running.phase === 'password' ? '正在更换备份密码，请在更换完成后再试' : '正在备份，请在备份完成后再更改密码');
      if (!controls.password) return no(400, '请先设置备份密码');
      if (body.old !== controls.sent) return no(400, '旧密码错误');
      if (typeof body.new !== 'string' || body.new.length < MIN_PASSWORD) return no(400, `新密码至少 ${MIN_PASSWORD} 个字`);
      if (body.new === body.old) return no(400, '新密码不能与旧密码相同');
      controls.sent = body.new;
      void changeAll();
      return ok();
    }
    if (path === BACKUP_TEST_PATH) {
      if (!controls.password) return { status: 200, body: { ok: false, message: '请先设置备份密码' } };
      controls.remote = body;
      await pass(path, controls.settle);
      return { status: 200, body: controls.tested ?? { ok: true, message: '已连接：此位置尚无备份，添加后将创建备份' } };
    }
    if (path === BACKUP_ADD_PATH && (body.kind === 'sftp' || body.kind === 's3')) {
      if (!controls.password) return no(400, '请先设置备份密码');
      controls.remote = body;
      await pass(path, controls.settle);
      if (controls.tested && !controls.tested.ok) return no(400, controls.tested.message);
      const { location, name } = placeOf(body);
      const same = controls.destinations.find((one) => one.location === location);
      if (same) return no(400, `此位置已添加为备份位置「${same.name}」`);
      const given = typeof body.name === 'string' ? body.name.trim() : '';
      controls.destinations.push({ id: `r${controls.destinations.length + 1}${Date.now() % 1000}`, kind: body.kind, name: given || name, location, reachable: true });
      return ok();
    }
    if (path === BACKUP_ADD_PATH) {
      if (!controls.password) return no(400, '请先设置备份密码');
      const chosen = typeof body.path === 'string' ? body.path : '';
      await pass(path, controls.settle);
      if (controls.addReject) return no(400, controls.addReject);
      const location = `${chosen}/${BACKUP_FOLDER}`;
      const same = controls.destinations.find((one) => one.location === location);
      if (same) return no(400, `此文件夹已添加为备份位置「${same.name}」`);
      const given = typeof body.name === 'string' ? body.name.trim() : '';
      const parts = chosen.split('/').filter(Boolean);
      const name = given || (parts[0] === 'Volumes' && parts[1] ? parts[1] : (parts.at(-1) ?? '备份'));
      controls.destinations.push({ id: `d${controls.destinations.length + 1}${Date.now() % 1000}`, kind: 'folder', name, location, reachable: true });
      return ok();
    }
    if (path === BACKUP_REMOVE_PATH) {
      if (controls.running) return no(409, '正在备份，请在备份完成后再移除');
      const before = controls.destinations.length;
      controls.destinations = controls.destinations.filter((one) => one.id !== body.id);
      return controls.destinations.length < before ? ok() : no(404, '此备份位置不存在');
    }
    if (path === BACKUP_SCHEDULE_PATH) {
      const { mode, hours, hour, only_on_power: power } = body;
      if (!['hours', 'daily', 'idle', 'manual'].includes(mode as string)) return no(400, 'mode 要是 hours、daily、idle 或者 manual');
      if (!EVERY_HOURS.some((one) => one === hours)) return no(400, `备份间隔只能为 ${EVERY_HOURS.join('、')} 小时`);
      if (!Number.isInteger(hour) || (hour as number) < 0 || (hour as number) > 23) return no(400, '每天的备份时间应为 0～23 点');
      if (typeof power !== 'boolean') return no(400, 'only_on_power 要写成 true 或者 false');
      if (controls.scheduleReject) return no(400, controls.scheduleReject);
      controls.schedule = { mode: mode as string, hours: hours as number, hour: hour as number, only_on_power: power };
      return ok();
    }
    if (path === BACKUP_HISTORY_PATH) {
      await pass(path, controls.historyWait);
      const target = controls.destinations.find((one) => one.id === body.id);
      if (!target) return no(404, '此备份位置不存在');
      if (controls.historyReject) return no(400, controls.historyReject);
      return { status: 200, body: { versions: controls.versions[target.id] ?? [] } };
    }
    if (path === BACKUP_MACS_PATH) {
      if (body.choice !== 'retired' && body.choice !== 'separate') return no(400, 'choice 要是 retired 或者 separate');
      if (body.choice === 'separate' && controls.running) return no(409, '正在备份，请在备份完成后再试');
      const other = controls.destinations.find((one) => one.other)?.other;
      controls.chose = body.choice;
      controls.merged = body.merge === true;
      controls.destinations = controls.destinations.map(({ other: _other, ...rest }) => rest);
      if (controls.merged && body.choice === 'retired' && other) merge(other.at);
      return ok();
    }
    if (path === BACKUP_DRILL_PATH) {
      if (restore.restoring()) return no(409, '正在从备份还原，请在还原完成后再演练');
      if (!controls.password) return no(400, '请先设置备份密码');
      const target = controls.destinations.find((one) => one.id === body.id);
      if (!target) return no(404, '此备份位置不存在');
      if (controls.running) return no(409, controls.running.phase === 'drill' ? '正在进行恢复演练，请在演练完成后再试' : '正在备份，请在备份完成后再演练');
      if (!target.reachable) return no(400, `找不到 ${target.location}：外接硬盘未连接，请连接后再演练`);
      if (!target.last_ok_at) return no(400, `「${target.name}」尚未成功备份，请先点「立即备份」`);
      if (controls.drillReject) return no(400, controls.drillReject);
      void performDrill(target.id);
      return ok();
    }
    if (path === BACKUP_RUN_PATH) {
      if (restore.restoring()) return no(409, '正在从备份还原，请在还原完成后再备份');
      if (!controls.password) return no(400, '请先设置备份密码');
      if (!controls.destinations.length) return no(400, '请先添加备份位置');
      if (!controls.running) void perform().then(() => tidy.work());
      return ok();
    }
    return no(404, `没有这个接口：${path}`);
  }

  return { controls, paths: [...BACKUP_PATHS, ...RESTORE_PATHS, ...TIDY_PATHS], answer, pick: (): Reply => ({ status: 200, body: { path: controls.pick } }) };
}
