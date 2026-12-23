// 打包成一份静态网页，之后装进 himind.app，用 himind 自己的网址前缀打开（docs/adr/0007）。
// 路径都写成相对的（base: './'），不认网页放在哪个网址下。
// 两页：index.html 是窗口里的界面；design.html 是设计规范页（零件全貌），只在检查里打开。
// 另打一个 page-frame.js（名字固定、不带编号）：公众号原版框里 himind 自己跑的那一小段，外框读它放进框里（original-page 模块的 lib/frame.ts）。
import react from '@vitejs/plugin-react';
import { defineConfig } from 'vitest/config';

// 网页文件的完整路径（不管在哪个文件夹里跑打包；文件夹名里有中文时 URL 会转码，这里转回来）
const page = (name: string) => decodeURIComponent(new URL(name, import.meta.url).pathname);

export default defineConfig({
  base: './',
  plugins: [react()],
  build: {
    outDir: 'dist',
    emptyOutDir: true,
    rolldownOptions: {
      input: { index: page('index.html'), design: page('design.html'), 'page-frame': page('src/original-page/lib/frame.ts') },
      output: { entryFileNames: (chunk) => (chunk.name === 'page-frame' ? 'page-frame.js' : 'assets/[name]-[hash].js') },
    },
  },
  // 一条最多跑 60 秒（默认 5 秒）：平时一条不到 1 秒，电脑很忙时造十万条假数据的那几条要十几秒（2026-12-23 #669 的 CI）；真停住的 60 秒也停
  test: { include: ['src/**/*.test.ts', 'src/**/*.test.tsx'], testTimeout: 60_000, hookTimeout: 60_000 },
});
