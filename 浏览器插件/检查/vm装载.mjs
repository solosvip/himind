// 插件小测试共用：把插件脚本按 manifest 的分组装进隔离的 vm 里跑（单元测试.mjs、公众号单元测试.mjs）。
import { readFileSync } from "node:fs";
import vm from "node:vm";

/** 插件里的一个文件（路径从插件根算） */
export function read(file) {
  return readFileSync(new URL(`../${file}`, import.meta.url), "utf8");
}

/** 几个脚本按先后装进同一个隔离环境；context 里给它们要用的（浏览器自带、vm 里没有的，比如 URL） */
export function load(files, context = {}) {
  context.globalThis = context;
  vm.createContext(context);
  for (const file of files) vm.runInContext(read(file), context, { filename: file });
  return context;
}

/** vm 里造的对象原型不同，比内容前先转成普通 JSON */
export function plain(value) {
  return JSON.parse(JSON.stringify(value));
}
