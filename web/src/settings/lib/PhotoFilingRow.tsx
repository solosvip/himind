// 设置「AI 功能」的「功能分配」里图片自动归类那一行（图片页第 02 张）：照画面放进图片自己的分类，用语义搜索的那个模型，在本机算。
// 不用选模型，只有一个开关；语义搜索没开时照样能开关，写清这会儿不归。
import type { WindowShell } from '../../bridge';
import { Switch } from '../../parts';
import { Row } from './Group';
import { useRemote, valueOf } from './useRemote';
import { useSettingsChange } from './useSettingsChange';

const NAME = '图片自动归类';

export function PhotoFilingRow({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const settings = useRemote('设置', () => shell.settings.read(), { online });
  const local = useRemote('本地模型和处理', () => shell.settings.local(), { online });
  const { saving, save, whyOf } = useSettingsChange(shell, settings);
  const saved = valueOf(settings.remote);
  const semantic = valueOf(local.remote)?.models.find((one) => one.key === 'semantic');
  const ready = !semantic || (semantic.state === 'ready' && semantic.on);
  const why = whyOf(NAME);
  return (
    <Row
      label={NAME}
      desc={why ? <span data-tone="error">{why}</span> : ready ? '在本机识别画面，有把握的才放进图片的分类' : '未开启语义搜索，图片不会自动归类'}
      data-row={NAME}
    >
      <Switch
        checked={saving?.change.photoFiling ?? saved?.photoFiling ?? false}
        label={NAME}
        disabled={!saved || online === false || saving !== null}
        onChange={(photoFiling) => void save(NAME, { photoFiling })}
      />
    </Row>
  );
}
