// 「收集」页的「来源」一组（界面整理第 07 张，2026-12-22 用户定）：一个网站一行，在这一行里看全——打开就存、下载图片、下载视频三样打勾。
// 原来分在「浏览器插件」页的自动保存和「资料库」页的下载媒体里，同一个网站要跑两处改。
// - 打开就存（默认都不勾）：插件在 Chrome 里打开文章、笔记、帖子、视频时来要这一项；himind 没开时照上次要到的走。
// - 下载图片、视频：总开关开着、勾着、这个来源能下才下（mediaDownload.ts）。总开关关着时这两列变淡、点不了。
//   原地址几天就失效的来源（Instagram，Instagram这条线第 04 张）例外：默认就勾着，总开关关着也照下、照样能改；去掉勾以前先说清以后会怎样。
//   图默认就存到本机的来源（GitHub，GitHub这条线第 18 张）也不看总开关，去掉勾不用问。
//   存好以后，开始下了的问以前没下的补不补、不下了的问已经下好的删不删（backfillPrompts）；下面的「下载状态」说补到哪了。
// - 收件箱里的推文单独一行：只管从收件箱打开的推文，在 X 上平常浏览的不存，所以不能写在 X 那一行里。
// 点了马上存进后台，没存上退回后台记着的、那一行写为什么。做不到的那一格是一道短横。
import { useEffect, useState, type ReactNode } from 'react';
import type { MediaDownload, MediaSource, Settings, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { CheckRow, Switch } from '../../parts';
import { sourceById } from '../../sources';
import { confirmStop, offerBackfill, offerRemove } from './backfillPrompts';
import { DownloadStatus } from './DownloadStatus';
import { Group, Row } from './Group';
import {
  changedChoice, downloadingChoice, expires, isEmptyChoice, MEDIA_KINDS, MEDIA_NOTE, standing, switchDesc, ticking, type MediaKind,
} from './mediaDownload';
import './sources.css';
import { autoKeyOf, listedSources, sourceDesc } from './sourceTable';
import { useRemote, valueOf, type RemoteHandle } from './useRemote';
import { useSettingsChange } from './useSettingsChange';

const SWITCH = '下载图片和视频';
const INBOX_ROW = '收件箱里的推文';
const POLL_BACKFILL = 2000;

export function SourcesGroup({ shell, online, settings }: { shell: WindowShell; online: boolean | null; settings: RemoteHandle<Settings> }) {
  const stored = valueOf(settings.remote);
  const { saving, save, whyOf } = useSettingsChange(shell, settings);
  const [backfilling, setBackfilling] = useState(false);
  const backfill = useRemote('补下载', () => shell.backfill.state(), { online, every: backfilling ? POLL_BACKFILL : undefined });
  const progress = valueOf(backfill.remote);
  useEffect(() => setBackfilling(progress !== undefined && (progress.phase === 'running' || progress.phase === 'resting')), [progress]);
  // 点了、还没存上时先照点的画
  const shown = stored && saving ? ({ ...stored, ...saving.change } as Settings) : stored;
  const usable = !!shown && online !== false && !saving;
  const media = shown?.mediaDownload;
  const listed = shown ? listedSources(shown.mediaSources, shell.preview) : [];

  const saveMedia = async (row: string, next: MediaDownload) => {
    const before = stored?.mediaDownload;
    const after = await save(row, { mediaDownload: next });
    if (!after) return;
    if (before) {
      const { gained, lost } = changedChoice(before, after.mediaDownload, listedSources(after.mediaSources, shell.preview));
      const context = { shell, started: backfill.set, freed: () => {} };
      if (!isEmptyChoice(gained)) await offerBackfill(context, gained);
      if (!isEmptyChoice(lost)) await offerRemove(context, lost);
    }
    void backfill.reload();
  };

  /** 点了一格：原地址几天就失效的来源要去掉勾，先问一声 */
  const tick = async (now: MediaDownload, id: string, kind: MediaKind) => {
    if (expires(id) && now[kind].includes(id) && !(await confirmStop(id, kind))) return;
    await saveMedia(id, ticking(now, id, kind));
  };

  const reading = settings.remote.state === 'error' ? `无法读取当前设置：${settings.remote.message}` : '正在读取当前设置';
  const note = (row: string, normal: ReactNode) => (whyOf(row) ? <span data-tone="error">{whyOf(row)}</span> : normal);
  return (
    <>
      <Group title="来源" note={MEDIA_NOTE} data-group="来源">
        <Row
          label={SWITCH}
          desc={note(SWITCH, media ? switchDesc(media, listed) : reading)}
          data-row="下载媒体"
        >
          <Switch
            checked={media?.enabled ?? false}
            label={SWITCH}
            disabled={!usable}
            onChange={(on) => media && void saveMedia(SWITCH, { ...media, enabled: on })}
          />
        </Row>
        {shown && media && (
          <div className="set-sources" role="table" aria-label="来源">
            <div className="set-source set-source-head" role="row">
              <span role="columnheader" aria-label="来源" />
              <span role="columnheader">打开就存</span>
              <span role="columnheader">下载图片</span>
              <span role="columnheader">下载视频</span>
            </div>
            {listed.map((source) => (
              <SourceRow
                key={source.id}
                source={source}
                settings={shown}
                desc={note(source.id, sourceDesc(source.id, shown))}
                disabled={!usable}
                onAuto={(key, on) => void save(source.id, { [key]: on })}
                onMedia={(kind) => void tick(media, source.id, kind)}
              />
            ))}
          </div>
        )}
        {shown && (
          <Row
            label={INBOX_ROW}
            desc={note(INBOX_ROW, shown.inboxTweetAutoSave ? '从收件箱打开的推文即保存；在 X 上浏览的推文不会自动保存' : '关闭时，点推文上的按钮保存')}
            data-row="收件箱里的推文自动保存"
          >
            <Switch
              checked={shown.inboxTweetAutoSave}
              label="收件箱里的推文自动保存"
              disabled={!usable}
              onChange={(on) => void save(INBOX_ROW, { inboxTweetAutoSave: on })}
            />
          </Row>
        )}
      </Group>
      {/* 设置还没读回来也先放上：它自己一进来就去问后台，和设置同一拨回来，头一次进这一页不多等一来一回（待定第 95 张） */}
      <DownloadStatus
        shell={shell}
        online={online}
        backfill={backfill}
        choice={stored ? downloadingChoice(stored.mediaDownload, listedSources(stored.mediaSources, shell.preview)) : null}
      />
    </>
  );
}

function SourceRow({ source, settings, desc, disabled, onAuto, onMedia }: {
  source: MediaSource;
  settings: Settings;
  desc: ReactNode;
  disabled: boolean;
  onAuto(key: NonNullable<ReturnType<typeof autoKeyOf>>, on: boolean): void;
  onMedia(kind: MediaKind): void;
}) {
  const known = sourceById(source.id);
  const name = known?.name ?? source.id;
  const auto = autoKeyOf(source.id);
  const media = settings.mediaDownload;
  return (
    <div className="set-source" role="row" aria-label={name} data-source={source.id}>
      <div className="set-source-name" role="rowheader">
        {known && <Icon name={known.icon} />}
        <div className="set-text">
          <div className="set-label">{name}</div>
          <div className="set-desc">{desc}</div>
        </div>
      </div>
      <Cell
        label={`${name}：打开就存`}
        kind="auto"
        can={auto !== null}
        checked={auto !== null && settings[auto]}
        disabled={disabled}
        onChange={(on) => auto && onAuto(auto, on)}
      />
      {MEDIA_KINDS.map(({ kind, name: what }) => (
        <Cell
          key={kind}
          label={`${name}：下载${what}`}
          kind={kind}
          can={source[kind]}
          checked={media[kind].includes(source.id)}
          disabled={disabled || (!media.enabled && !standing(source.id))}
          onChange={() => onMedia(kind)}
        />
      ))}
    </div>
  );
}

function Cell({ label, kind, can, checked, disabled, onChange }: {
  label: string;
  kind: string;
  can: boolean;
  checked: boolean;
  disabled: boolean;
  onChange(on: boolean): void;
}) {
  return (
    <span className="set-source-cell" role="cell">
      {can ? (
        <CheckRow kind="inline" checked={checked} disabled={disabled} data-kind-of={kind} aria-label={label} title={label} onChange={onChange}>
          {null}
        </CheckRow>
      ) : (
        <i role="img" aria-label={`${label}，不支持`} />
      )}
    </span>
  );
}
