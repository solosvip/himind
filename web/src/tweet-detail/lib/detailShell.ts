// 详情里图上点右键的「导出图片」「下载图片」要经外框（待定第 48 张、下载与导出第 03 张）：推文、推文串、评论、长文里的图都经这里拿外框，
// 和开着的是哪一条收藏（推文串、评论里的图也存在它名下，认是资料库里哪个文件用），用上下文传下去，不一层层递。
// backup：这一条只在备份里的图片、视频（备份整理第 10 张，detailRestore.tsx 照它画「从备份恢复」）。
import { createContext, useContext } from 'react';
import type { DetailBackup, Shell } from '../../bridge';

export const ShellContext = createContext<{ shell: Shell; item: number; backup?: DetailBackup | null } | null>(null);
export const useDetailShell = () => useContext(ShellContext);
