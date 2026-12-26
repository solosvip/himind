// 设置「给其他 AI 用」里「本地模型」那一组（本地模型共享第 03 张，docs/adr/0018；后台 Sharing/、Window/SharingRoutes.swift）：
// 第一行是开关（默认关），下面一句写现在能用哪些模型；打开后多出接口地址（「复制地址」）、每个拿了密钥的程序一行
// （今天用了几次、最近什么时候；「复制接入信息」一次复制地址、密钥、模型名，「更多」里「查看接入信息」逐项看、逐项复制，
// 和删除，删之前问一句），最后一行「添加程序」（ProgramSheet）。
// 关着时程序还记着，只是收起来不列。程序用了几次后台记着、不推：这一页开着就隔一会儿再要一回。
// 后台连不上时开关、按钮点不了，列表照上次读到的画。
import { useState } from 'react';
import type { Sharing, SharingProgram, WindowShell } from '../../bridge';
import { askConfirm, Button, openMenu, showToast, Switch } from '../../parts';
import { AccessSheet, type Access } from './AccessSheet';
import { Group, Row } from './Group';
import { ProgramSheet } from './ProgramSheet';
import { accessText, SHARING_NOTE, SHARING_TITLE, switchDesc, usedText } from './sharing';
import { useSheetFor } from './sheetForm';
import { useRemote, valueOf } from './useRemote';
import './aiModels.css';

/** 这一页开着时隔多久再要一回（程序用了几次跟着变） */
const POLL = 5000;

export function SharingGroup({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const { remote, set } = useRemote(SHARING_TITLE, () => shell.settings.sharing(), { online, every: POLL });
  const sharing = valueOf(remote);
  const [busy, setBusy] = useState(false);
  const [adding, setAdding] = useState(false);
  const [viewing, setViewing] = useState<Access | null>(null);
  const shown = useSheetFor(viewing);
  const off = busy || online === false || sharing === undefined;
  const failed = (message: string, offline: boolean) => showToast(offline ? '无法连接后台，操作未完成' : `操作失败：${message}`, { icon: 'alert' });
  const copy = (text: string, what: string) => {
    shell.copyText(text);
    showToast(`已复制${what}`, { icon: 'copy' });
  };

  const turn = async (on: boolean) => {
    setBusy(true);
    const result = await shell.settings.changeSharing({ on });
    setBusy(false);
    if (!result.ok) return failed(result.message, result.reason === 'offline');
    set(result.value);
  };
  /** 密钥网页不存：要复制、要看时再问后台要一回；地址和模型照这会儿读到的 */
  const access = async (program: SharingProgram): Promise<Access | null> => {
    const result = await shell.settings.programKey(program.id);
    if (!result.ok || !sharing) {
      if (!result.ok) failed(result.message, result.reason === 'offline');
      return null;
    }
    return { name: program.name, key: result.value.key, sharing };
  };
  const copyAccess = async (program: SharingProgram) => {
    const one = await access(program);
    if (one) copy(accessText(one.sharing, one.key), `「${one.name}」的接入信息`);
  };
  const view = async (program: SharingProgram) => setViewing(await access(program));
  const remove = async (program: SharingProgram) => {
    const yes = await askConfirm({
      title: `删除「${program.name}」？`,
      detail: `删除后，「${program.name}」将无法再使用本地模型；需要时可以重新添加，并填写新的密钥。`,
      confirmLabel: '删除',
    });
    if (!yes) return;
    setBusy(true);
    const result = await shell.settings.changeSharing({ remove: program.id });
    setBusy(false);
    if (!result.ok) return failed(result.message, result.reason === 'offline');
    set(result.value);
    showToast(`已删除「${program.name}」`, { icon: 'trash' });
  };

  return (
    <>
      <Group title={SHARING_TITLE} note={SHARING_NOTE} data-group={SHARING_TITLE}>
        {sharing ? (
          <Opened sharing={sharing} disabled={off} onTurn={(on) => void turn(on)} onCopy={copy} onCopyAccess={(one) => void copyAccess(one)}
            onView={(one) => void view(one)} onRemove={(one) => void remove(one)} onAdd={() => setAdding(true)} />
        ) : (
          <div className="set-row">
            <div className="set-text">
              <div className="set-desc">{remote.state === 'error' ? `无法读取：${remote.message}` : '正在读取'}</div>
            </div>
          </div>
        )}
      </Group>
      <ProgramSheet open={adding} shell={shell} onClose={() => setAdding(false)} onAdded={set} onCopy={copy} />
      {shown.shown && (
        <AccessSheet key={shown.key} open={viewing !== null} title="接入信息" access={shown.shown}
          onClose={() => setViewing(null)} onCopy={copy} />
      )}
    </>
  );
}

function Opened({ sharing, disabled, onTurn, onCopy, onCopyAccess, onView, onRemove, onAdd }: {
  sharing: Sharing;
  disabled: boolean;
  onTurn(on: boolean): void;
  onCopy(text: string, what: string): void;
  onCopyAccess(program: SharingProgram): void;
  onView(program: SharingProgram): void;
  onRemove(program: SharingProgram): void;
  onAdd(): void;
}) {
  const now = new Date();
  const desc = switchDesc(sharing);
  return (
    <>
      <Row label="允许其他程序使用" desc={sharing.on && sharing.error ? <span data-tone="error">{desc}</span> : desc} data-row="共享">
        <Switch checked={sharing.on} label="允许其他程序使用" disabled={disabled} onChange={onTurn} />
      </Row>
      {sharing.on && (
        <>
          <Row label="接口地址" desc={<span className="set-mono">{sharing.address}</span>} data-row="接口地址">
            <Button size="sm" disabled={disabled} onClick={() => onCopy(sharing.address, '接口地址')}>
              复制地址
            </Button>
          </Row>
          {sharing.programs.map((one) => (
            <Row key={one.id} label={one.name} desc={usedText(one, now)} data-row={`程序 ${one.id}`}>
              <Button size="sm" disabled={disabled} onClick={() => onCopyAccess(one)}>
                复制接入信息
              </Button>
              <Button
                size="sm"
                disabled={disabled}
                aria-haspopup="menu"
                aria-label={`管理「${one.name}」`}
                onClick={(event) => openMenu(event.currentTarget, [
                  { label: '查看接入信息', onSelect: () => onView(one) },
                  { label: '删除', danger: true, onSelect: () => onRemove(one) },
                ], { align: 'end' })}
              >
                管理
              </Button>
            </Row>
          ))}
          <button type="button" className="set-add part-focus" disabled={disabled} onClick={onAdd}>
            添加程序
          </button>
        </>
      )}
    </>
  );
}
