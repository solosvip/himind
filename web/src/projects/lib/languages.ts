// 语言前面那个小圆点的颜色，照 GitHub 自己的配色（github-linguist）：看惯了，不念字也认得。名单上没有的画灰的。
export const LANGUAGE_COLORS: Record<string, string> = {
  Assembly: '#6E4C13', Astro: '#FF5A03', C: '#555555', 'C#': '#178600', 'C++': '#F34B7D', CMake: '#DA3434', // 样式例外：GitHub 给这几种语言定的颜色
  CSS: '#663399', Clojure: '#DB5855', Dart: '#00B4AB', Dockerfile: '#384D54', Elixir: '#6E4A7E', // 样式例外：GitHub 给这几种语言定的颜色
  Elm: '#60B5CC', Erlang: '#B83998', Fortran: '#4D41B1', 'F#': '#B845FC', GDScript: '#355570', // 样式例外：GitHub 给这几种语言定的颜色
  GLSL: '#5686A5', Go: '#00ADD8', Groovy: '#4298B8', HCL: '#844FBA', HTML: '#E34C26', Haskell: '#5E5086', // 样式例外：GitHub 给这几种语言定的颜色
  Java: '#B07219', JavaScript: '#F1E05A', Julia: '#A270BA', 'Jupyter Notebook': '#DA5B0B', Just: '#384D54', // 样式例外：GitHub 给这几种语言定的颜色
  Kotlin: '#A97BFF', LLVM: '#185619', Lua: '#000080', MDX: '#FCB32C', MLIR: '#5EC8DB', Makefile: '#427819', // 样式例外：GitHub 给这几种语言定的颜色
  Markdown: '#083FA1', Mojo: '#FF4C1F', Nim: '#FFC200', Nix: '#7E7EFF', OCaml: '#EF7A08', // 样式例外：GitHub 给这几种语言定的颜色
  'Objective-C': '#438EFF', PHP: '#4F5D95', Perl: '#0298C3', PowerShell: '#012456', Python: '#3572A5', // 样式例外：GitHub 给这几种语言定的颜色
  QML: '#44A51C', R: '#198CE7', Ruby: '#701516', Rust: '#DEA584', SCSS: '#C6538C', Sass: '#A53B70', // 样式例外：GitHub 给这几种语言定的颜色
  Scala: '#C22D40', Shell: '#89E051', Solidity: '#AA6746', Svelte: '#FF3E00', Swift: '#F05138', // 样式例外：GitHub 给这几种语言定的颜色
  TeX: '#3D6117', TypeScript: '#3178C6', Typst: '#239DAD', 'Vim Script': '#199F4B', Vue: '#41B883', // 样式例外：GitHub 给这几种语言定的颜色
  WebAssembly: '#04133B', Zig: '#EC915C', // 样式例外：GitHub 给这几种语言定的颜色
};
