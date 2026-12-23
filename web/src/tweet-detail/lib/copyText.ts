// 详情里的「复制」（长文里作者贴的代码块右上角那颗，待定第 27 张）：经外框拷进剪贴板，提示条说已复制。
// 用上下文传下去（推文、推文串、评论里的长文都经这里），不一层层递。
import { createContext, useContext } from 'react';

export const CopyContext = createContext<(text: string) => void>(() => {});
export const useCopy = () => useContext(CopyContext);
