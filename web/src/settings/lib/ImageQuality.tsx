// 资料库页的「图片」一组：图片清晰度滑块（规格用户故事 16、17）。左「省空间」右「高清」，真实质量 70～95、默认 80。
// 拖的时候数字和「约为原图的多少」每一帧跟着变；松手或键盘挪一格马上存进后台，没有「保存」按钮。
// 没存上（后台没开、回了错）不装作存好了：滑块退回后台记着的那一档，行里写为什么。只影响以后新存的图片。
// 现在不下载图片（媒体下载第 01 张）：整组变淡、拖不了，写「现在不下载图片」。设置由资料库页要来、和「下载媒体」共用。
import { useRef, useState } from 'react';
import type { Settings, WindowShell } from '../../bridge';
import { Slider } from '../../parts';
import { Group, Row } from './Group';
import { downloadsImages } from './mediaDownload';
import { estimateText } from './sizes';
import { listedSources } from './sourceTable';
import { valueOf, type RemoteHandle } from './useRemote';

export function ImageQuality({ shell, online, settings }: { shell: WindowShell; online: boolean | null; settings: RemoteHandle<Settings> }) {
  const { remote, set } = settings;
  const saved = valueOf(remote);
  // 拖着、存着的时候显示这一档；null 是照后台记着的
  const [draft, setDraft] = useState<number | null>(null);
  const [problem, setProblem] = useState<string | null>(null);
  const saving = useRef<Promise<void> | null>(null);
  const wanted = useRef<number | null>(null);

  const save = (quality: number) => {
    wanted.current = quality;
    if (saving.current) return;
    const run = async () => {
      while (wanted.current !== null) {
        const next = wanted.current;
        wanted.current = null;
        const result = await shell.settings.change({ imageQuality: next });
        if (result.ok) {
          set(result.value);
          setProblem(null);
          if (wanted.current === null) setDraft(null);
        } else if (wanted.current === null) {
          // 这一回没存上；存着的时候又定了一档就接着存那一档（它存上了，这回的错就不提）
          setDraft(null);
          setProblem(result.reason === 'offline' ? '无法连接后台，设置未保存' : `保存失败：${result.message}`);
        }
      }
      saving.current = null;
    };
    saving.current = run();
  };

  const off = saved !== undefined && !downloadsImages(saved.mediaDownload, listedSources(saved.mediaSources, shell.preview));
  const usable = saved !== undefined && online !== false && !off;
  const quality = draft ?? saved?.imageQuality ?? 80;
  const desc = (settings: Settings | undefined) => {
    if (!settings) return remote.state === 'error' ? `无法读取当前设置：${remote.message}` : '正在读取当前设置';
    if (off) return '未开启图片下载';
    const estimate = estimateText(settings, quality);
    return problem && draft === null ? `${problem}，仍为 ${settings.imageQuality}` : estimate;
  };
  return (
    <Group title="图片" note="图片以原尺寸存储为 WebP。更改仅影响之后保存的图片。" off={off} data-group="图片">
      <Row label="图片清晰度" desc={<span data-tone={problem && draft === null ? 'error' : undefined}>{desc(saved)}</span>} data-row="图片清晰度">
        <span className="set-num" aria-hidden="true">
          {saved ? quality : '—'}
        </span>
      </Row>
      <div className="set-slider">
        <Slider
          label="图片清晰度"
          value={quality}
          min={saved?.imageQualityMin ?? 70}
          max={saved?.imageQualityMax ?? 95}
          valueText={saved ? `${quality}，${estimateText(saved, quality)}` : undefined}
          startLabel="节省空间"
          endLabel="高清"
          disabled={!usable}
          onInput={(value) => {
            setProblem(null);
            setDraft(value);
          }}
          onCommit={(value) => save(value)}
        />
      </div>
    </Group>
  );
}
