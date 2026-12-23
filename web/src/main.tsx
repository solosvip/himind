// 网页的入口：铺上设计令牌，接上外框（在 himind 里是真的，别处是假的），问后台窗口铺哪种纸、改过哪些快捷键、导出放哪、导到哪了、公众号列表怎么排，
// 把整个界面挂到 #root 上；
// 第一次打开、资料库还没定放哪时先出第一屏（第 1 段第 36 张）。
import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import './styles/tokens.css';
import { App } from './app';
import { connectShell } from './bridge';
import { FirstRun } from './first-run';
import { startWechatLook } from './item-list';
import { startExportJob, startExportPlace, startRestore } from './media-files';
import { startPaper } from './paper';
import { showToast } from './parts';
import { startShortcuts } from './shortcuts';

const root = document.getElementById('root');
if (!root) throw new Error('index.html 里找不到 #root');
connectShell().then(
  (shell) => {
    startPaper(shell);
    startShortcuts(shell, (problem) => showToast(problem, { icon: 'alert' }));
    startExportPlace(shell);
    startExportJob(shell);
    startRestore(shell);
    startWechatLook(shell);
    createRoot(root).render(
      <StrictMode>
        <FirstRun shell={shell}>
          <App shell={shell} />
        </FirstRun>
      </StrictMode>,
    );
  },
  (error: unknown) => {
    root.textContent = `窗口无法打开：${String(error)}`;
  },
);
