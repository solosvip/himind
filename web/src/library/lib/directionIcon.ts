// 拆解方向的图标：后台记的是一个名字（方向那份说明头上写的），照它挑网页里现成的图标；不认得的画一份文档。
import { iconNames, type IconName } from '../../icons';

const KNOWN: Record<string, IconName> = {
  sparkles: 'spark',
  lightbulb: 'cat-bulb',
  toolbox: 'cat-wrench',
};

export function directionIcon(name: string): IconName {
  return KNOWN[name] ?? iconNames.find((one) => one === name) ?? 'doc';
}
