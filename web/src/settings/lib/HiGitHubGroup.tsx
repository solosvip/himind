// 设置「高级」里从 HiGitHub 导入的一组（GitHub这条线第 06 张）：选 HiGitHub 下载的完整导出 → 弹窗里说清几个新的、几个已有、分类怎么对 →
// 点「开始导入」才动。选错了文件那一行换成红字写哪里不对。导完以后多一行说明书还剩几个，能暂停、继续；下载不了的另起一行，能重试。
// 正在导时每秒问一次，在下说明书时三秒一次，别的时候不问。
// 和导入旧推文一样只给少数人用，放在「高级」里；「GitHub 星标」那一页也放一份 onlyActive 的：正在导、停住了、说明书还没下完时才出来。
import { useState } from 'react';
import type { HiGitHubImport, HiGitHubLook, Result, WindowShell } from '../../bridge';
import { Button, CheckRow, Facts, Sheet, showToast, StatusMark } from '../../parts';
import { countText, dateText } from '../../shared';
import { Group, Row } from './Group';
import { importedLine, lookFacts, readmesLine } from './higithubState';
import { useSheetFor } from './sheetForm';
import { useNow } from './useNow';
import { useRemote, valueOf } from './useRemote';

const POLL_MOVING = 1000;
const POLL_READMES = 3000;
const every = (state: HiGitHubImport | undefined) => (state?.phase === 'running' ? POLL_MOVING : state?.left ? POLL_READMES : undefined);

const why = (result: Extract<Result<unknown>, { ok: false }>) => (result.reason === 'offline' ? '无法连接后台，请稍后重试' : result.message);

export function HiGitHubGroup({ shell, online, onlyActive = false }: { shell: WindowShell; online: boolean | null; onlyActive?: boolean }) {
  const { remote, set } = useRemote('从 HiGitHub 导入', () => shell.higithub.read(), { online, every });
  const now = useNow(POLL_READMES);
  const [busy, setBusy] = useState<'pick' | 'readmes' | 'retry' | null>(null);
  /** 选的文件哪里不对 */
  const [problem, setProblem] = useState<string | null>(null);
  const [look, setLook] = useState<HiGitHubLook | null>(null);
  const state = valueOf(remote);
  const off = online === false || !state || busy !== null;
  const line = state && importedLine(state);
  const active = !!state && (state.phase === 'running' || state.phase === 'failed' || state.left > 0 || state.missing > 0);
  const readmes = state && readmesLine(state, now);

  const pick = async () => {
    setBusy('pick');
    setProblem(null);
    const picked = await shell.higithub.pick();
    const seen = picked.ok && picked.value !== null ? await shell.higithub.look(picked.value) : null;
    setBusy(null);
    if (!picked.ok) return setProblem(why(picked));
    if (!seen) return;
    if (!seen.ok) return setProblem(why(seen));
    setLook(seen.value);
  };
  const tell = async (name: 'readmes' | 'retry', action: 'pause' | 'resume' | 'retry') => {
    setBusy(name);
    const result = await shell.higithub.readmes(action);
    setBusy(null);
    if (!result.ok) return showToast(why(result), { icon: 'alert' });
    set(result.value);
  };

  if (onlyActive && !active) return null;

  const mark = problem ? 'failed' : (line?.mark ?? 'idle');
  const failed = problem !== null || line?.tone === 'error';
  const text = problem ?? line?.desc ?? (online === false ? '无法连接后台，无法导入' : remote.state === 'error' ? `无法读取：${remote.message}` : '正在读取');
  return (
    <Group
      title="从 HiGitHub 导入"
      note="项目的中文介绍、标签、分类、封面和点星时间都从导出文件中读取，不使用 AI。说明书不在文件中，导入后逐个从 GitHub 下载。himind 仅读取所选文件，不会修改或移动。"
      data-group="从 HiGitHub 导入"
    >
      <Row
        label={problem ? '导入 HiGitHub 中的项目' : (line?.label ?? '导入 HiGitHub 中的项目')}
        desc={<span data-tone={failed ? 'error' : undefined} role={failed ? 'alert' : undefined}>{text}</span>}
        lead={mark !== 'idle' && <StatusMark state={mark} value={line?.progress ?? 0} label="导入的进度" />}
        data-row="导入"
      >
        {state?.phase !== 'running' && (
          <Button size="sm" busy={busy === 'pick'} disabled={off} onClick={() => void pick()}>
            选择文件
          </Button>
        )}
      </Row>
      {state && readmes && (
        <Row lead={<StatusMark state={readmes.mark} />} label={readmes.label} desc={readmes.desc} data-row="说明书">
          <Button size="sm" busy={busy === 'readmes'} disabled={off} onClick={() => void tell('readmes', state.paused ? 'resume' : 'pause')}>
            {state.paused ? '继续' : '暂停'}
          </Button>
        </Row>
      )}
      {!!state?.missing && (
        <Row
          lead={<StatusMark state="attention" />}
          label={`${countText(state.missing, ' ')} 个项目的说明书无法下载`}
          desc="项目可能已删除或设为私密，点开项目可查看原因"
          data-row="无法下载"
        >
          <Button size="sm" busy={busy === 'retry'} disabled={off} onClick={() => void tell('retry', 'retry')}>
            重试
          </Button>
        </Row>
      )}
      <LookSheet
        look={look}
        shell={shell}
        onClose={() => setLook(null)}
        onStarted={(next) => {
          set(next);
          setLook(null);
        }}
      />
    </Group>
  );
}

function LookSheet({ look, ...rest }: { look: HiGitHubLook | null; shell: WindowShell; onClose(): void; onStarted(state: HiGitHubImport): void }) {
  const { shown, key } = useSheetFor(look);
  return shown && <LookBody key={key} open={look !== null} look={shown} {...rest} />;
}

function LookBody({ open, look, shell, onClose, onStarted }: {
  open: boolean;
  look: HiGitHubLook;
  shell: WindowShell;
  onClose(): void;
  onStarted(state: HiGitHubImport): void;
}) {
  const [archived, setArchived] = useState(false);
  const [busy, setBusy] = useState(false);
  const [refused, setRefused] = useState<string | null>(null);
  const start = async () => {
    setBusy(true);
    const result = await shell.higithub.start(look.path, archived);
    setBusy(false);
    if (result.ok) onStarted(result.value);
    else setRefused(why(result));
  };
  return (
    <Sheet
      open={open}
      onClose={onClose}
      title="从 HiGitHub 导入"
      foot={
        <>
          <span className="sheet-gap" />
          <Button onClick={onClose}>取消</Button>
          <Button variant="primary" busy={busy} disabled={busy} onClick={() => void start()} data-act="start">
            开始导入
          </Button>
        </>
      }
    >
      <p className="set-sheet-lead">
        {look.exportedAt ? `${dateText(look.exportedAt, new Date())}导出的文件。` : ''}已放好的分类和写过的收藏原因不会改动。
      </p>
      <Facts {...lookFacts(look, archived)} />
      {look.archived.total > 0 && (
        <CheckRow className="set-sheet-check" checked={archived} disabled={busy} onChange={setArchived}>
          同时导入在 HiGitHub 中已归档的 {countText(look.archived.total, ' ')} 个项目
        </CheckRow>
      )}
      {refused && (
        <p className="set-form-status" role="alert" data-tone="error">
          {refused}
        </p>
      )}
    </Sheet>
  );
}
