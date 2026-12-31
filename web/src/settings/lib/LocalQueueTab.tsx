// 设置的「本地处理」页（第 34 张工单，新原型 设置.js 的 queue、schedule）：本地处理只给语义搜索干活——收藏要建索引。
// 本地语音识别不在这里排（新原型写它也排在这里）：视频什么时候转照设置「视频转写」那一组，和网上的服务同一个队伍（视频转文字第 03 张）。
// 语义搜索选了接口的向量模型时（待定第 303 张）：进度照写，名字写在说明里；「处理方式」只管本机模型，不出。
// 语义搜索没打开时没有活可排：只说去哪打开（「去打开」到本地模型页），下面「什么时候处理」那一组变淡、点不了。
// 有活时：已处理「18,240 / 52,000 条」、百分之几还剩几条约多久、「立即开始 / 暂停」和一条粗的进度条；都处理完了按钮灰着（怎么写在 queueState.ts）。
// 什么时候处理：只在夜里（几点到几点）/ 马上 / 电脑空闲时，只在插电时，慢速模式。处理的进度后台不推，这一页开着时隔一会儿再要一次。
// 后台从搜索第 06 张接上（之前跟着知识库藏着）：还要多久照后台量出来的一条几秒算。
// 内存统筹（本地模型统一管理第 03 张）：因为内存不够两个本地模型一起跑、排着时，进度下面写在等谁；点「现在开始」时要等的，提示条照实说。
import { useState } from 'react';
import type { Local, LocalQueue, QueueChange, QueueMode, WindowShell } from '../../bridge';
import { navGo, SETTINGS } from '../../nav';
import { Button, Progress, Segmented, showToast, Switch, TextInput } from '../../parts';
import { memorySize } from '../../shared';
import { Group, Row } from './Group';
import { isStuck, n, percent, progressText, runButton, startedToast } from './queueState';
import { valueOf, type RemoteHandle } from './useRemote';

const MODES: readonly { value: QueueMode; label: string }[] = [
  { value: 'night', label: '夜间' },
  { value: 'now', label: '立即' },
  { value: 'idle', label: '电脑空闲时' },
];

/** 选的那一种什么时候处理 */
const MODE_DESC: Record<QueueMode, string> = { night: '在设定的时间段内处理', now: '有需要处理的内容时立即处理', idle: '电脑闲置 10 分钟后处理' };

/** models：本地模型和处理队列，「AI 功能」那一页要一份、几处一起用 */
export function LocalQueueTab({ shell, models: { remote, set } }: { shell: WindowShell; models: RemoteHandle<Local> }) {
  const local = valueOf(remote);
  const change = async (what: QueueChange) => {
    const result = await shell.settings.queue(what);
    if (!result.ok) return showToast(result.reason === 'offline' ? '无法连接后台，未能保存' : `保存失败：${result.message}`, { icon: 'alert' });
    set(result.value);
    if (what.running === undefined) return;
    const toast = startedToast(what.running, result.value.queue);
    if (toast) showToast(toast.text, toast.info ? { icon: 'info' } : undefined);
  };
  // 后台没写处理队列（第 06 张以前的后台）：和读不到一样说
  if (!local?.queue) {
    return (
      <Group title="处理进度" data-group="处理进度">
        <Row label={remote.state === 'error' ? `无法读取：${remote.message}` : local ? '暂无处理队列' : '正在读取'} />
      </Group>
    );
  }
  const queue = local.queue;
  const semantic = local.models.find((one) => one.key === 'semantic');
  const { meaning } = local, by = meaning?.online;
  return (
    <>
      {meaning ? (
        <Group
          title="处理进度"
          note={`${by ? `使用「${by}」，` : ''}从新到旧为收藏建立语义搜索所需的索引，可随时暂停并从暂停处继续。`}
          data-group="处理进度"
        >
          <Progressing queue={queue} onRun={(running) => void change({ running })} />
        </Group>
      ) : (
        <Group title="处理进度" data-group="处理进度">
          <Row label="没有需要处理的内容" desc="语义搜索未开启，开启后在此显示处理进度" data-row="没有活">
            <Button size="sm" onClick={() => navGo({ source: SETTINGS, path: ['模型', '本地模型'] }, { root: true })}>
              前往本地模型
            </Button>
          </Row>
        </Group>
      )}
      {by === undefined && <Schedule queue={queue} off={!meaning} memory={semantic?.memory ?? null} onChange={(what) => void change(what)} />}
    </>
  );
}

function Progressing({ queue, onRun }: { queue: LocalQueue; onRun(running: boolean): void }) {
  const { label, can } = runButton(queue);
  return (
    <div className="q-card">
      <div className="q-top">
        <div className="set-text">
          <div className="set-label">已处理</div>
          <div className="q-num">{`${n(queue.done)} / ${n(queue.total)} 条`}</div>
          <div className="set-desc" data-waiting={queue.waitingFor ? '' : undefined} data-tone={isStuck(queue) ? 'error' : undefined}>
            {progressText(queue)}
          </div>
        </div>
        <Button variant={queue.running || !can ? 'secondary' : 'primary'} disabled={!can} data-act="run" onClick={() => onRun(!queue.running)}>
          {label}
        </Button>
      </div>
      <Progress value={percent(queue)} size="lg" label="本地处理进度" />
    </div>
  );
}

function Schedule({ queue, off, memory, onChange }: { queue: LocalQueue; off: boolean; memory: number | null; onChange(what: QueueChange): void }) {
  // 时间框里打着的字（打完离开或回车才存；不像钟点的不存，回到原来的）
  const [typing, setTyping] = useState<{ from?: string; to?: string }>({});
  const clock = (which: 'from' | 'to', label: string) => (
    <TextInput
      aria-label={label}
      value={typing[which] ?? queue[which]}
      onChange={(event) => setTyping({ ...typing, [which]: event.target.value })}
      onKeyDown={(event) => event.key === 'Enter' && event.currentTarget.blur()}
      onBlur={(event) => {
        const text = event.currentTarget.value.trim().replace('：', ':');
        const fixed = /^\d{1,2}:\d{2}$/.test(text) ? text.padStart(5, '0') : null;
        setTyping({ ...typing, [which]: undefined });
        if (fixed && fixed !== queue[which] && Number(fixed.slice(0, 2)) < 24 && Number(fixed.slice(3)) < 60) onChange({ [which]: fixed });
      }}
    />
  );
  return (
    <Group
      title="处理方式"
      note={`${memory ? `处理时约占 ${memorySize(memory)} 内存，` : ''}期间电脑不会睡眠（可关闭屏幕），处理完成或到达结束时间后自动恢复。`}
      off={off}
      data-group="什么时候处理"
    >
      <Row label="处理时间" desc={MODE_DESC[queue.mode]} data-row="处理时间">
        <Segmented options={MODES} value={queue.mode} surface="block" label="处理时间" onChange={(mode) => onChange({ mode })} />
      </Row>
      {queue.mode === 'night' && (
        <Row label="时间段" desc="到时自动开始和停止" data-row="时间段">
          <span className="set-time">
            {clock('from', '开始时间')}
            <span>至</span>
            {clock('to', '结束时间')}
          </span>
        </Row>
      )}
      <Row label="仅在接通电源时处理" desc="使用电池时不处理" data-row="插电">
        <Switch checked={queue.plug} label="仅在接通电源时处理" onChange={(plug) => onChange({ plug })} />
      </Row>
      <Row label="慢速模式" desc="降低风扇噪音，用时更长" data-row="慢速">
        <Switch checked={queue.slow} label="慢速模式" onChange={(slow) => onChange({ slow })} />
      </Row>
    </Group>
  );
}
