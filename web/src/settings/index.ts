// 设置模块（第 1 段第 21 张工单）：设置的右边（SettingsPage）、侧栏下半截的分页（SettingsNav）、打开设置到哪一页。对外只有这一个入口。
export { ADVANCED, openAdvanced, useAdvanced } from './lib/advanced';
export { recipientOf } from './lib/decision';
export { heldText, stoppedText } from './lib/introsState';
export { pickFeatureModel } from './lib/pickModel';
export { openShortcuts } from './lib/openShortcuts';
export { noteSettingsTab, settingsHome, settingsTab, settingsTitle } from './lib/settingsHome';
export { SettingsNav } from './lib/SettingsNav';
export { SettingsPage } from './lib/SettingsPage';
export { tabByName } from './lib/tabs';
export type { Tab } from './lib/tabs';
