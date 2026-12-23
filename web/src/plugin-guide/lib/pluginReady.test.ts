import { describe, expect, it } from 'vitest';
import type { PluginStatus } from '../../bridge';
import { compareVersions, pluginConnected, pluginNeedsReinstall, pluginReady } from './pluginReady';

const now = new Date('2026-12-08T10:00:00Z');
const ago = (minutes: number) => new Date(now.getTime() - minutes * 60_000);

describe('插件装好了没有（插件跟着himind走第 04 张）', () => {
  it('几分钟内来过算连着；隔久了、从没来过不算', () => {
    expect(pluginConnected(status({ seenAt: ago(1) }), now)).toBe(true);
    expect(pluginConnected(status({ seenAt: ago(5) }), now)).toBe(true);
    expect(pluginConnected(status({ seenAt: ago(6) }), now), '防：Chrome 关了很久，引导还说插件已连接').toBe(false);
    expect(pluginConnected(status({}), now)).toBe(false);
  });

  it('重新加载过还旧（不是从 himind 的文件夹装的）：连着也算没装好，要重装', () => {
    const stuck = status({ seenAt: ago(0), version: '0.4.6', bundled: '0.4.7', stuck: true });
    expect(pluginNeedsReinstall(stuck)).toBe(true);
    expect(pluginReady(stuck, now), '防：从设置打开引导重装，一打开就说「插件已连接」').toBe(false);
    // 重装好了：新装的插件报到不说 stuck、版本一样
    expect(pluginReady(status({ seenAt: ago(0), version: '0.4.7', bundled: '0.4.7' }), now)).toBe(true);
    // 说了 stuck 但版本已经一样（himind 降回去了）：不算要重装
    expect(pluginNeedsReinstall(status({ version: '0.4.7', bundled: '0.4.7', stuck: true }))).toBe(false);
  });

  it('不知道两边版本的（旧插件不报到、开发时直接跑的后台）：连着就算装好了', () => {
    expect(pluginReady(status({ seenAt: ago(1), stuck: true }), now)).toBe(true);
    expect(pluginReady(status({ seenAt: ago(1), version: '0.4.5' }), now)).toBe(true);
  });

  it('版本按段比数字，不按字比（防：0.4.10 被当成比 0.4.9 旧）', () => {
    expect(compareVersions('0.4.9', '0.4.10')).toBeLessThan(0);
    expect(compareVersions('0.5', '0.4.10')).toBeGreaterThan(0);
    expect(compareVersions('1.0', '1')).toBe(0);
  });
});

/** 插件状态：没写的是 null，没说 stuck */
function status(given: Partial<PluginStatus>): PluginStatus {
  return { seenAt: null, savedAt: null, version: null, bundled: null, stuck: false, ...given };
}
