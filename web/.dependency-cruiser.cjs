// @ts-check
// 网页模块的边界（AGENTS.md H 段「目录结构」）：web/src 下每个文件夹是一个模块（深模块：接口小、里面能力强）。
// 模块对外只经它最外层的文件（入口，通常是 index.ts）；实现放在子文件夹（lib/ 等）里，别的模块不许直接引用。
// 模块自己的文件之间随便引用；小测试和被测文件放在一起（*.test.ts），算模块自己的文件。
// 跑法：在 web/ 里 npm run lint:boundaries（tools/checkBoundaries.mjs，会核对每个文件都真的被查到）。
// 照 matt-00b-setup-ts-deep-modules 的模板改的：根目录换成 src，src/ 最外层的 main.tsx 也算模块外面，没有 tests/ 文件夹那两条。

/** 模块都在这里，一层，一个文件夹一个模块，模块里不再套模块 */
const PACKAGES_ROOT = "src";

const R = PACKAGES_ROOT;
const MODULE = `^${R}/[^/]+$`;
/** 模块的内部：模块文件夹里子文件夹中的任何文件。模块最外层的文件是入口，不算内部。 */
const PACKAGE_INTERNALS = `^${R}/[^/]+/[^/]+/`;

/** @type {import('dependency-cruiser').IConfiguration} */
module.exports = {
  forbidden: [
    {
      name: "entrypoint-boundary-from-app",
      comment: "模块外面的代码（比如 src/main.tsx）只能引用模块的入口文件，不能引用它子文件夹里的文件。",
      severity: "error",
      from: { pathNot: `^${R}/[^/]+/` }, // 引用方不在任何模块文件夹里
      to: { path: PACKAGE_INTERNALS },
    },
    {
      name: "entrypoint-boundary-across-packages",
      comment: "模块自己的文件之间随便引用；引用别的模块只能经它的入口文件。",
      severity: "error",
      from: { path: `^${R}/([^/]+)/` }, // 引用方在模块 $1 里
      to: {
        path: PACKAGE_INTERNALS,
        pathNot: `^${R}/$1/`, // 同一个模块里的，随便引用
      },
    },
    {
      name: "no-circular",
      comment: "不许互相引用绕成圈。",
      severity: "error",
      from: {},
      to: { circular: true },
    },
    {
      name: "no-circular-modules",
      comment: "模块和模块之间也不许绕成圈，哪怕绕圈的是几个不同的文件：谁在底层、谁在上层就说不清了。",
      severity: "error",
      scope: "folder", // 按文件夹看：甲模块用了乙，乙（或乙用到的）又用回甲
      from: { path: MODULE },
      to: { path: MODULE, circular: true }, // 模块自己里外两层互相引用不算
    },
    // 开 PR 前拷问因为有这几条，不再问网页模块的依赖方向（scripts/guard/guard.json 的 script_checked）：管松了就没人管了。
  ],
  options: {
    doNotFollow: { path: "node_modules" },
    tsConfig: { fileName: "tsconfig.json" },
    enhancedResolveOptions: {
      extensions: [".ts", ".tsx", ".js", ".jsx", ".json"],
    },
  },
};
