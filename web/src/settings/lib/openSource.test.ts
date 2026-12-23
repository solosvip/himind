import { expect, test } from 'vitest';
import resolved from '../../../../app/Package.resolved?raw';
import lock from '../../../package-lock.json';
import manifest from '../../../package.json';
import fetchScript from '../../../../工具/取外部程序.sh?raw';
import { COMPONENTS } from './openSource';

const version = (name: string) => COMPONENTS.find((component) => component.name === name)?.version;
const locked = (name: string) => (lock.packages as Record<string, { version?: string }>)[`node_modules/${name}`]?.version;

test('「关于」里列的和应用里真带着的一样：后台的库、界面的库、备份程序都在，版本对得上', () => {
  // 防：加了、升了库，「关于」里还是旧的（许可要求写明用了什么）
  const pins = (JSON.parse(resolved) as { pins: { identity: string; state: { version: string } }[] }).pins;
  expect(pins.map((pin) => pin.identity)).toEqual(['libwebp-xcode']);
  expect(version('libwebp')).toBe(pins[0]?.state.version);

  expect(Object.keys(manifest.dependencies).sort()).toEqual(['@videojs/react', 'react', 'react-dom']);
  expect(version('React')).toBe(locked('react'));
  expect(version('React DOM')).toBe(locked('react-dom'));
  expect(version('scheduler')).toBe(locked('scheduler'));
  // Video.js 的几个包一个版本
  for (const part of ['react', 'core', 'store', 'utils', 'media']) expect(locked(`@videojs/${part}`), part).toBe(version('Video.js'));
  expect(version('react-compiler-runtime')).toBe(locked('react-compiler-runtime'));
  // 放进 himind.app 的备份程序：版本照下载它的脚本
  expect(version('restic')).toBe(/^version=(\S+)$/m.exec(fetchScript)?.[1]);
  expect(COMPONENTS.every((component) => component.license && component.url.startsWith('https://'))).toBe(true);
});
