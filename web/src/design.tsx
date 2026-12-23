// 设计规范页的入口（design.html）：铺上设计令牌，把零件全貌挂到 #root 上。不接外框，只在检查里打开。
import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import './styles/tokens.css';
import { DesignSpec } from './design-spec';

const root = document.getElementById('root');
if (!root) throw new Error('design.html 里找不到 #root');
createRoot(root).render(
  <StrictMode>
    <DesignSpec />
  </StrictMode>,
);
