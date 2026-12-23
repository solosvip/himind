// 备份那几条怎么发（第 1 段第 27 张工单；自动备份的规矩、历史版本是第 29 张，从备份还原是第 30 张）。shell.ts 把它要的几样（要一回、改一回、叫外框弹面板选文件夹）交过来。
import {
  BACKUP_ADD_PATH,
  BACKUP_CHANGE_PASSWORD_PATH,
  BACKUP_DRILL_PATH,
  BACKUP_HISTORY_PATH,
  BACKUP_MACS_PATH,
  BACKUP_PASSWORD_PATH,
  BACKUP_PATH,
  BACKUP_REMOVE_PATH,
  BACKUP_RUN_PATH,
  BACKUP_SCHEDULE_PATH,
  BACKUP_TEST_PATH,
  parseBackup,
  parseHistory,
  parseTested,
  remoteBody,
  scheduleBody,
  type BackupApi,
} from './backupProtocol';
import { BACKUP_MACS_EXTRA_PATH, parseMacExtra } from './macsProtocol';
import { parseChecked, parseRestore, RESTORE_CHECK_PATH, RESTORE_PATH, RESTORE_PAUSE_PATH, RESTORE_START_PATH, restoreBody } from './restoreProtocol';
import type { Result } from './shell';
import { parseTidyList, TIDY_DECIDE_PATH, TIDY_ERASE_PATH, TIDY_PATH, tidyQuery } from './tidyProtocol';

export type { BackupApi };

export interface BackupWire {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  send<T>(method: 'PUT' | 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  /** 叫外框弹面板选一个文件夹，点了取消是 null */
  pickFolder(): Promise<Result<string | null>>;
}

export function backupApi({ get, send, pickFolder }: BackupWire): BackupApi {
  return {
    state: () => get(BACKUP_PATH, [], parseBackup, '备份'),
    setPassword: (password) => send('POST', BACKUP_PASSWORD_PATH, { password }, parseBackup, '备份'),
    changePassword: (old, next) => send('POST', BACKUP_CHANGE_PASSWORD_PATH, { old, new: next }, parseBackup, '备份'),
    pickFolder,
    addFolder: (path, name) => send('POST', BACKUP_ADD_PATH, { kind: 'folder', path, name }, parseBackup, '备份'),
    test: (fields) => send('POST', BACKUP_TEST_PATH, remoteBody(fields), parseTested, '测试连接'),
    addRemote: (fields) => send('POST', BACKUP_ADD_PATH, remoteBody(fields), parseBackup, '备份'),
    remove: (id) => send('POST', BACKUP_REMOVE_PATH, { id }, parseBackup, '备份'),
    run: () => send('POST', BACKUP_RUN_PATH, {}, parseBackup, '备份'),
    setSchedule: (schedule) => send('POST', BACKUP_SCHEDULE_PATH, scheduleBody(schedule), parseBackup, '备份'),
    history: (id) => send('POST', BACKUP_HISTORY_PATH, { id }, parseHistory, '历史版本'),
    drill: (id) => send('POST', BACKUP_DRILL_PATH, { id }, parseBackup, '恢复演练'),
    macs: (choice, merge = false) => send('POST', BACKUP_MACS_PATH, merge ? { choice, merge } : { choice }, parseBackup, '备份'),
    macsExtra: () => get(BACKUP_MACS_EXTRA_PATH, [], parseMacExtra, '另一台 Mac 的收藏'),
    restore: {
      state: () => get(RESTORE_PATH, [], parseRestore, '还原'),
      check: (from, password) => send('POST', RESTORE_CHECK_PATH, restoreBody(from, password), parseChecked, '查找备份的结果'),
      start: (from, password, library) => send('POST', RESTORE_START_PATH, restoreBody(from, password, library), parseRestore, '还原'),
      pause: (paused) => send('POST', RESTORE_PAUSE_PATH, { paused }, parseRestore, '还原'),
    },
    tidy: {
      list: (kind) => get(TIDY_PATH, tidyQuery(kind), parseTidyList, '备份与本机的差异'),
      decide: (decisions) => send('POST', TIDY_DECIDE_PATH, { decisions }, parseBackup, '备份'),
      erase: (folders) => send('POST', TIDY_ERASE_PATH, { folders }, parseBackup, '备份'),
    },
  };
}
