// 从备份还原：那里有几个资料库的备份（两台 Mac 各用各的，备份整理第 02 张，照用户点过头的小样）时，「查找备份」后多一行挑还原哪台的。
// 一台一行：电脑名，右边写最近一份什么时候、多少文件多大；默认最近备份的那台，选中的右边一个勾。
import type { RestoreMac } from '../../bridge';
import { Icon } from '../../icons';
import { versionDesc } from './HistorySheet';
import './macPick.css';
import { versionText } from './scheduleText';

/** 升级前备份的没记是哪台 */
const nameOf = (mac: RestoreMac) => mac.name ?? '旧版 himind 的备份';

export function MacPick({ macs, value, onChange }: { macs: readonly RestoreMac[]; value: string | null; onChange(library: string): void }) {
  const now = new Date();
  return (
    <div className="set-form-row set-macs-row" data-field="mac">
      <span>Mac</span>
      <div className="set-macs" role="radiogroup" aria-label="还原哪台 Mac 的备份">
        {macs.map((mac) => {
          const size = versionDesc({ id: '', time: mac.time, files: mac.files, bytes: mac.bytes });
          return (
            <button
              key={mac.library}
              type="button"
              role="radio"
              aria-checked={mac.library === value}
              className="set-mac part-focus"
              onClick={() => onChange(mac.library)}
            >
              <span className="set-mac-name">{nameOf(mac)}</span>
              <span className="set-mac-desc">{[versionText(mac.time, now), size].filter(Boolean).join(' · ')}</span>
              <span className="set-mac-check">{mac.library === value && <Icon name="check" size="sm" />}</span>
            </button>
          );
        })}
      </div>
    </div>
  );
}
