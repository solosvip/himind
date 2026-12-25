// 设置「模型」页的「视频转写」一组（视频转文字第 01 张）：六行——
// - 用什么转：先不转 / 本机模型（第 03 张）/ 网上的语音识别服务。选网上的、还没填地址和模型名时直接弹出填的窗口，存了才算选上；
//   选本机模型随时存得上，本地语音识别还没下好、关着时说差什么（后台回的 missing）。
// - 什么时候转（第 04 张）：我自己点了才转（默认）/ 视频存好就自动转（这条自己的视频下到资料库、或从电脑拖进来，就排上；评论里的不自动转，转过的不再转）。
// - 转完整理（第 05 张）：开着的转好以后交给设置「AI 功能」里分给「校对」的模型，加标点、分段、去口头禅、改听错的字（第 06 张）；
//   说明写用的哪个模型（待定第 29 张），没分模型时写去上面选。
// - 外文的转完翻成中文（待定第 29 张）：开着的外文整理好（关着整理的转好）以后交给分给「外文翻译」的模型，两页都翻；默认关（网上的模型按次收费）。
//   说明照整理那一行写用的哪个模型，没分模型时写去上面选。
// - 本机模型：写用哪个模型、多大、转一分钟约多久，「下载并使用」一下选上本机模型、开始下载本地语音识别（第 03 张），下的时候写到几成；
//   暂停、打开关掉、删掉在设置「模型」（和语义搜索一样），按钮去那里。
// - 网上的语音识别服务：写是哪家、哪个模型（照「模型」那一组的写法），「设置」弹出填地址、模型名、密钥的窗口（TranscribeSheet）。
// - 视频下载工具（YouTube这条线第 08 张，YouTubeToolsRow）：无字幕的 YouTube 视频转写、下载哔哩哔哩的视频要的工具，下好没有、哪一版、检查更新。
// 密钥只送给后台、存进钥匙串，网页这边只知道有没有。
import { useEffect, useRef, useState } from 'react';
import { TRANSCRIBE_ENGINES, type LocalModel, type TranscribeEngine, type TranscribeSettings, type TranscribeWhen, type WindowShell } from '../../bridge';
import { navGo, SETTINGS } from '../../nav';
import { Button, Select, showToast, Switch } from '../../parts';
import { Group, Row } from './Group';
import { ASR_SPEED, MODEL_COPY } from './localModels';
import { providerOf } from './provider';
import { TranscribeSheet } from './TranscribeSheet';
import { useRemote, valueOf } from './useRemote';
import { YouTubeToolsRow } from './YouTubeToolsRow';

/** 弹出的窗口存了以后「用什么转」是什么：从「设置」打开的照旧，从选「网上的」打开的是 online */
type SheetFor = { engine: TranscribeEngine | null };

const filled = (now: TranscribeSettings) => now.url !== '' && now.model !== '';
/** 下着本地语音识别时隔多久再问一回下到哪了 */
const POLL = 1000;
const toLocalModels = () => navGo({ source: SETTINGS, path: ['模型', '本地模型'] }, { root: true });

/** 「用什么转」那一行的说明：选了的能转时说在哪点，选了本机模型还没准备好时说差什么 */
function engineDesc(now: TranscribeSettings | undefined): string {
  if (!now?.engine) return '选择一种方式后，即可转写视频';
  if (!now.ready && now.engine === 'local') return now.missing ?? '本地语音识别尚未下载';
  return '在详情的「视频文字」中点「转写」';
}

/** 「本机模型」那一行：本地语音识别下到哪了，按钮写做什么（download 是「下载并使用」，不然去「本地模型」） */
function localRow(asr: LocalModel | undefined, problem: string | null): { desc: string; button: string; download?: 'download' | 'resume' } {
  if (!asr) return { desc: problem ? `无法读取：${problem}` : '正在读取', button: '管理' };
  if (asr.state === 'none') return { desc: `约 ${MODEL_COPY.asr.size} · ${ASR_SPEED}`, button: '下载并使用', download: 'download' };
  if (asr.state === 'failed') return { desc: `下载失败（${asr.progress}%）：${asr.error ?? '原因未知'}`, button: '继续下载', download: 'resume' };
  if (asr.state !== 'ready') return { desc: `已下载 ${asr.progress}%`, button: '管理' };
  if (!asr.on) return { desc: '已下载，未开启', button: '管理' };
  return { desc: '已开启，音频不会上传', button: '管理' };
}

/** 「什么时候转」那一行的说明：马上转时说哪些会转；服务没设好时说下好的也不会转。写短，下拉框留在右边（待定第 29 张） */
function whenDesc(now: TranscribeSettings | undefined): string {
  if (now?.when !== 'downloaded') return '在详情或列表的「更多」菜单中点「转写」';
  if (!now.ready) return now.engine === 'local' ? '本地语音识别下载并开启后，才会自动转写' : '语音识别服务设置完成后，才会自动转写';
  return '视频下载或添加到资料库后自动转写，评论中的视频除外';
}

/** 「自动校对」那一行的说明：开着时写用的哪个模型（tidyModel 是它的名字，待定第 29 张）；没分模型时说转好的只留原文 */
function tidyDesc(now: TranscribeSettings | undefined, tidyModel: string | null): string {
  if (!now?.tidy) return '添加标点和分段，更正识别错误，不改变原意';
  if (tidyModel === null) return '请先在「功能分配」中为「校对」选择模型';
  return `使用 ${tidyModel}，可在「功能分配」中更换`;
}

/** 「转完翻成中文」那一行的说明：开着时写用的哪个模型；没分模型时说转好的不翻 */
function translateDesc(now: TranscribeSettings | undefined, translateModel: string | null): string {
  if (!now?.translate) return '将外文文字稿译为中文';
  if (translateModel === null) return '请先在「功能分配」中为「翻译」选择模型';
  return `使用 ${translateModel}，可在「功能分配」中更换`;
}

interface TranscribeGroupProps {
  shell: WindowShell;
  online: boolean | null;
  /** 分给「校对」「翻译」的模型叫什么；没分是 null */
  tidyModel: string | null;
  translateModel: string | null;
}

export function TranscribeGroup({ shell, online, tidyModel, translateModel }: TranscribeGroupProps) {
  const { remote, set, reload } = useRemote('转写', () => shell.transcribe.settings(), { online });
  const now = valueOf(remote);
  const [downloading, setDownloading] = useState(false);
  const models = useRemote('本地模型和处理', () => shell.settings.local(), { online, every: downloading ? POLL : undefined });
  const asr = valueOf(models.remote)?.models.find((one) => one.key === 'asr');
  const local = localRow(asr, models.remote.state === 'error' ? models.remote.message : null);
  if (downloading !== (asr?.state === 'downloading')) setDownloading(asr?.state === 'downloading');
  // 下完了（或者停了）：「用什么转」那一行跟着变成能转了
  const wasDownloading = useRef(false);
  useEffect(() => {
    if (wasDownloading.current && !downloading) void reload();
    wasDownloading.current = downloading;
  }, [downloading, reload]);
  const [sheet, setSheet] = useState<SheetFor | null>(null);
  const off = online === false || now === undefined;

  /** 下拉里改了一项就存（地址、模型名照存着的送回去，密钥不送） */
  const change = async (pick: { engine: TranscribeEngine | null } | { when: TranscribeWhen } | { tidy: boolean } | { translate: boolean }) => {
    if (!now) return;
    if ('engine' in pick && pick.engine === 'online' && !filled(now)) return setSheet({ engine: pick.engine });
    const result = await shell.transcribe.save({ engine: now.engine, url: now.url, model: now.model, ...pick });
    if (!result.ok) return showToast(result.reason === 'offline' ? '无法连接后台，未能修改' : `修改失败：${result.message}`, { icon: 'alert' });
    set(result.value);
    if ('engine' in pick && pick.engine === 'local' && result.value.missing) showToast(result.value.missing, { actions: [{ label: '前往下载', onClick: toLocalModels }] });
  };

  /** 「下载并使用」：选上本机模型（还没选的话），叫后台下本地语音识别，下好就用它转 */
  const downloadAndUse = async (action: 'download' | 'resume') => {
    if (!now) return;
    if (now.engine !== 'local') {
      const saved = await shell.transcribe.save({ engine: 'local', url: now.url, model: now.model });
      if (!saved.ok) return showToast(saved.reason === 'offline' ? '无法连接后台，下载未开始' : `下载未开始：${saved.message}`, { icon: 'alert' });
      set(saved.value);
    }
    const result = await shell.settings.model('asr', action);
    if (!result.ok) return showToast(result.reason === 'offline' ? '无法连接后台，下载未开始' : `下载未开始：${result.message}`, { icon: 'alert' });
    models.set(result.value);
    showToast(`正在下载本地语音识别（${MODEL_COPY.asr.size}），完成后自动使用`, { actions: [{ label: '查看', onClick: toLocalModels }] });
  };

  const service = !now
    ? remote.state === 'error'
      ? `无法读取：${remote.message}`
      : '正在读取'
    : filled(now)
      ? `${providerOf(now.url)} · ${now.model}${now.hasKey ? '' : ' · 未设置密钥'}`
      : '未设置';
  return (
    <>
      <Group title="语音识别" note="本地语音识别在本机运行，音频不会上传；在线语音识别服务会接收视频的音频。" data-group="语音识别">
        <Row label="本地语音识别" desc={local.desc} data-row="本机模型">
          <Button
            size="sm"
            disabled={local.download !== undefined && off}
            onClick={() => (local.download ? void downloadAndUse(local.download) : toLocalModels())}
          >
            {local.button}
          </Button>
        </Row>
        <Row label="在线语音识别服务" desc={service} data-row="网上的语音识别服务">
          <Button size="sm" disabled={off} onClick={() => setSheet({ engine: now?.engine ?? null })}>
            设置
          </Button>
        </Row>
      </Group>
      <Group title="视频转写" note="将视频中的语音转换为带时间戳的文字，存入收藏并可搜索。" data-group="视频转文字">
        <Row label="识别方式" desc={engineDesc(now)} data-row="用什么转">
          <Select
            value={now?.engine ?? ''}
            options={[
              { value: '', label: '不使用' },
              { value: 'local', label: '本地语音识别' },
              { value: 'online', label: '在线语音识别服务' },
            ]}
            label="视频转写的识别方式"
            disabled={off}
            className="set-pick"
            onChange={(value) => void change({ engine: TRANSCRIBE_ENGINES.find((one) => one === value) ?? null })}
          />
        </Row>
        <Row
          label="开始时机"
          desc={whenDesc(now)}
          data-row="什么时候转"
        >
          <Select
            value={now?.when ?? 'manual'}
            options={[
              { value: 'manual', label: '手动' },
              { value: 'downloaded', label: '存好后自动开始' },
            ]}
            label="视频转写的开始时机"
            disabled={off}
            className="set-pick"
            onChange={(value) => void change({ when: value === 'downloaded' ? 'downloaded' : 'manual' })}
          />
        </Row>
        <Row label="自动校对" desc={tidyDesc(now, tidyModel)} data-row="转完整理">
          <Switch checked={now?.tidy ?? false} label="自动校对" disabled={off} onChange={(tidy) => void change({ tidy })} />
        </Row>
        <Row label="自动翻译" desc={translateDesc(now, translateModel)} data-row="转完翻译">
          <Switch checked={now?.translate ?? false} label="自动翻译" disabled={off} onChange={(translate) => void change({ translate })} />
        </Row>
        <YouTubeToolsRow shell={shell} online={online} />
      </Group>
      <TranscribeSheet
        for={sheet && now ? { ...sheet, now } : null}
        shell={shell}
        onClose={() => setSheet(null)}
        onSaved={(saved) => {
          setSheet(null);
          set(saved);
          showToast(saved.ready ? '已保存，现在可以转写视频' : saved.engine === null ? '已保存，在「识别方式」中选择后生效' : '已保存');
        }}
      />
    </>
  );
}
