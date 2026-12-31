// 设置「AI 功能」的「功能分配」里图片自动归类那一行（图片页第 02 张）：照画面放进图片自己的分类，用语义搜索的那个模型，在本机算。
// 不用选模型，只有一个开关；语义搜索没开、用的是接口的向量模型（只认字，待定第 303 张）时照样能开关，写清这会儿不归。
import type { Local, WindowShell } from '../../bridge';
import { Switch } from '../../parts';
import { Row } from './Group';
import { useRemote, valueOf } from './useRemote';
import { useSettingsChange } from './useSettingsChange';

const NAME = '图片自动归类';

/** meaning：语义搜索这会儿找谁算；还没读到是 undefined */
export function PhotoFilingRow({ shell, online, meaning }: { shell: WindowShell; online: boolean | null; meaning: Local['meaning'] | 'unknown' }) {
  const settings = useRemote('设置', () => shell.settings.read(), { online });
  const { saving, save, whyOf } = useSettingsChange(shell, settings);
  const saved = valueOf(settings.remote);
  const by = meaning === 'unknown' ? undefined : meaning?.online;
  const idle = by ? `「${by}」不支持识别图片，图片不会自动归类` : '未开启语义搜索，图片不会自动归类';
  const why = whyOf(NAME);
  return (
    <Row
      label={NAME}
      desc={why ? <span data-tone="error">{why}</span> : meaning && !by ? '在本机识别画面，有把握的才放进图片的分类' : idle}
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
