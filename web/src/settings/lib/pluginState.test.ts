import { describe, expect, it } from 'vitest';
import type { PluginStatus } from '../../bridge';
import { pluginState, pluginVersion } from './pluginState';

const now = new Date('2026-11-11T03:00:00Z');
const ago = (minutes: number) => new Date(now.getTime() - minutes * 60_000);

describe('浏览器插件连没连上', () => {
  it('几分钟内来过算已连接，写上次存是什么时候', () => {
    expect(pluginState(status({ seenAt: ago(1), savedAt: ago(18) }), now)).toEqual({ kind: 'connected', note: '已连接 · 18分钟前保存过内容' });
    expect(pluginState(status({ seenAt: ago(0) }), now)).toEqual({ kind: 'connected', note: '已连接 · 尚未保存过内容' });
  });

  it('隔久了不算连着，写上次连上是什么时候', () => {
    // 防：Chrome 关了一下午还写「已连接」
    expect(pluginState(status({ seenAt: ago(6), savedAt: ago(60) }), now)).toEqual({ kind: 'away', note: '未连接 · 上次连接：6分钟前' });
  });

  it('从没来过：要装', () => {
    expect(pluginState(status({}), now)).toEqual({ kind: 'never' });
  });
});

describe('插件是哪一版（插件跟着himind走第 02 张）', () => {
  it('报到过写出版本；和 himind 附带的一样、更新、不知道附带的是哪一版时不多说', () => {
    expect(pluginVersion(status({ version: '0.4.5', bundled: '0.4.5' }))).toEqual({ value: '0.4.5', note: null });
    expect(pluginVersion(status({ version: '0.4.6', bundled: '0.4.5' }))).toEqual({ value: '0.4.6', note: null });
    expect(pluginVersion(status({ version: '0.4.5' }))).toEqual({ value: '0.4.5', note: null });
  });

  it('比 himind 附带的旧：说附带的是哪一版（防：插件没跟着 himind 更新，用户不知道）', () => {
    expect(pluginVersion(status({ version: '0.4.5', bundled: '0.4.10' }))?.note).toBe('himind 附带的是 0.4.10，Chrome 中的插件尚未更新');
  });

  it('重新加载过还旧（第 03 张）：说插件不是从 himind 的插件文件夹装的，请重新安装（防：一直写「尚未更新」，用户干等）', () => {
    expect(pluginVersion(status({ version: '0.4.6', bundled: '0.4.7', stuck: true }))?.note)
      .toBe('插件不是从 himind 的插件文件夹安装的，无法自动更新到 0.4.7，请重新安装');
    expect(pluginVersion(status({ version: '0.4.7', bundled: '0.4.7', stuck: true }))?.note, '防：装好了还叫用户重新安装').toBeNull();
  });

  it('没报到过（旧插件不报到）：不写这一行', () => {
    expect(pluginVersion(status({ bundled: '0.4.5' }))).toBeNull();
  });
});

/** 插件状态：没写的是 null */
function status(given: Partial<PluginStatus>): PluginStatus {
  return { seenAt: null, savedAt: null, version: null, bundled: null, stuck: false, ...given };
}
