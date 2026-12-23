// 设置「模型」页的「本地模型」一组（第 34 张工单，新原型 设置.js 的 localRow、aboutModel）：两个只在这台电脑上跑的模型，一个一行——
// 左边状态标记、名字、一句话说有什么用（后面「了解更多」）；右边按状态是「下载 5.4 GB」、「暂停 / 继续 / 重试」、下完以后的开关。
// 点「下载」先弹「了解更多」那个窗口说清楚（AboutModelSheet：能做什么、要下多大多久、放哪），确认了才开始；下完了那个窗口里能删除模型。
// 下载的进度后台不推：这一页开着、有在下的就隔一会儿再要一次。
// 搜索第 04 张接上后台的语义搜索：没下成的写停在哪、为什么，右边「重试」；下好了开着的写模型在不在内存里（要用时才加载，闲 10 分钟自己卸掉）；
// 关掉时问删不删（留着再打开不用重下，删掉腾出多少照后台量的）；下好的、下到一半的都能在「了解更多」里删，删之前问一句（再要得重下几个 GB）。
// 搜索第 05 张：删语义搜索的模型时，算好的语义索引一起删掉（以后再下要重算），问的时候写上。
// 平时只有语义搜索一行；本地语音识别等视频转文字第 03 张（?sources=all 时假外框才列它）。
// 给这台 Mac 上别的程序用在「给其他 AI 用」页（SharingGroup）。
import { useState } from 'react';
import type { LocalModel, ModelAction, ModelKey, WindowShell } from '../../bridge';
import { askConfirm, Button, showToast, StatusMark, Switch, type MarkState } from '../../parts';
import { sizeText } from '../../shared';
import { Group } from './Group';
import { AboutModelSheet } from './AboutModelSheet';
import { downloadText, MODEL_COPY } from './localModels';
import { useRemote, valueOf } from './useRemote';

/** 有在下的时候隔多久再要一次进度 */
const POLL = 600;

export function LocalModelsGroup({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const [about, setAbout] = useState<ModelKey | null>(null);
  const [busy, setBusy] = useState(false);
  const { remote, set } = useRemote('本地模型和处理', () => shell.settings.local(), { online, every: POLL });
  const local = valueOf(remote);
  /** bytes：删之前下到这台电脑上的有多大（删完后台说 0，提示条写腾出了多少） */
  const act = async (key: ModelKey, action: ModelAction, bytes = 0) => {
    setBusy(true);
    const result = await shell.settings.model(key, action);
    setBusy(false);
    if (!result.ok) return showToast(result.reason === 'offline' ? '无法连接后台，操作未完成' : `操作失败：${result.message}`, { icon: 'alert' });
    set(result.value);
    const copy = MODEL_COPY[key];
    if (action === 'on' || action === 'off') showToast(`${copy.title}已${action === 'on' ? '开启' : '关闭'}`);
    if (action === 'delete') showToast(`已删除${copy.title}的模型，释放 ${sizeText(bytes)}`, { icon: 'trash' });
  };
  /** 关掉时问删不删：默认保留（Esc、↩ 都是保留） */
  const turn = async (one: LocalModel, on: boolean) => {
    if (on) return act(one.key, 'on');
    const copy = MODEL_COPY[one.key];
    const size = sizeText(one.bytes);
    const remove = await askConfirm({
      title: `关闭${copy.title}？`,
      facts: [['模型大小', size]],
      detail: `保留模型，再次开启时无需重新下载${copy.removes ? `；删除时${copy.removes}` : ''}。`,
      confirmLabel: `删除并释放 ${size}`,
      cancelLabel: '保留模型',
      initial: 'no',
    });
    void act(one.key, remove ? 'delete' : 'off', one.bytes);
  };
  /** 「了解更多」里点删：再要得重下几个 GB，先问一句 */
  const remove = async (one: LocalModel) => {
    const copy = MODEL_COPY[one.key];
    const half = one.state !== 'ready';
    const yes = await askConfirm({
      title: half ? `删除${copy.title}未下载完的部分？` : `删除${copy.title}的模型？`,
      facts: [['可释放', sizeText(one.bytes)], ['重新下载', `约 ${copy.mins} 分钟（100 Mbps）`]],
      detail: !half && copy.removes ? `${copy.removes}。` : undefined,
      confirmLabel: '删除',
    });
    if (yes) void act(one.key, 'delete', one.bytes);
  };
  const model = (key: ModelKey) => local?.models.find((one) => one.key === key);
  const shown = about ? model(about) : undefined;
  return (
    <>
      <Group title="本地模型" note="在本机运行，内容不会上传。模型文件保存在资料库的「模型」文件夹中，与收藏分开存放。" data-group="本地模型">
        {local ? (
          local.models.map((one) => (
            <ModelRow
              key={one.key}
              model={one}
              disabled={busy || online === false}
              onAbout={() => setAbout(one.key)}
              onAct={(action) => void act(one.key, action)}
              onTurn={(on) => void turn(one, on)}
            />
          ))
        ) : (
          <div className="set-row">
            <div className="set-text">
              <div className="set-desc">{remote.state === 'error' ? `无法读取：${remote.message}` : '正在读取'}</div>
            </div>
          </div>
        )}
      </Group>
      <AboutModelSheet
        model={shown ?? null}
        onClose={() => setAbout(null)}
        onDownload={() => {
          if (about) void act(about, 'download');
          setAbout(null);
        }}
        onDelete={() => {
          if (shown) void remove(shown);
          setAbout(null);
        }}
      />
    </>
  );
}

/** 下好了开着时，「有什么用」后面接一句模型在不在内存里 */
function resting(model: LocalModel): string {
  if (model.state !== 'ready' || !model.on) return '';
  return model.running ? ' · 正在占用内存' : ' · 未占用内存';
}

/** 左边的状态标记（待定第 35 张）：开着绿勾，在下进度圈，暂停黄点，没下成红点，没下、下了关着灰点 */
function markOf(model: LocalModel): MarkState {
  if (model.state === 'ready') return model.on ? 'done' : 'idle';
  if (model.state === 'downloading') return 'progress';
  if (model.state === 'paused') return 'attention';
  if (model.state === 'failed') return 'failed';
  return 'idle';
}

function ModelRow(props: { model: LocalModel; disabled: boolean; onAbout(): void; onAct(action: ModelAction): void; onTurn(on: boolean): void }) {
  const { model, disabled, onAbout, onAct, onTurn } = props;
  const copy = MODEL_COPY[model.key];
  const loading = downloadText(model);
  /** 在下、停在半路时右边那颗按钮：在下是「暂停」，停着是「继续」，没下成是「重试」 */
  const stepLabel = model.state === 'paused' ? '继续' : model.state === 'failed' ? '重试' : '暂停';
  return (
    <div className="set-row" data-two="" data-model={model.key} data-state={model.state} data-running={model.running || undefined}>
      <StatusMark state={markOf(model)} value={model.progress} label={`${copy.title}下载进度`} />
      <div className="set-text">
        <div className="set-label">{copy.title}</div>
        <div className="set-desc">
          {loading ?? copy.use + resting(model)}
          {/* 在下的时候不给（先暂停才能删）；停在半路的点它能删掉下到一半的 */}
          {model.state !== 'downloading' && (
            <Button variant="plain" className="set-more" onClick={onAbout}>
              了解更多
            </Button>
          )}
        </div>
      </div>
      <div className="set-end">
        {model.state === 'ready' ? (
          <Switch checked={model.on} label={copy.title} disabled={disabled} onChange={onTurn} />
        ) : model.state === 'none' ? (
          <Button size="sm" disabled={disabled} onClick={onAbout}>{`下载 ${copy.size}`}</Button>
        ) : (
          <Button size="sm" disabled={disabled} onClick={() => onAct(model.state === 'downloading' ? 'pause' : 'resume')}>
            {stepLabel}
          </Button>
        )}
      </div>
    </div>
  );
}
