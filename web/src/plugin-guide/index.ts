// 安装浏览器插件的引导（插件跟着himind走第 04 张，2026-12-07 用户定的小样）：一步一屏、中间一大张示意图，鼠标演示这一步怎么做。
// 第一次打开 himind 选好资料库以后出（first-run），设置「收集」页的「安装引导」也打开它（settings）。
// 「插件装好了没有」也在这里：引导照它翻到「插件已连接」，设置页照它写「已连接」。对外只有这一个入口。
export { PluginGuide } from './lib/PluginGuide';
export { CONNECTED_WITHIN, compareVersions, pluginConnected, pluginNeedsReinstall, pluginReady } from './lib/pluginReady';
