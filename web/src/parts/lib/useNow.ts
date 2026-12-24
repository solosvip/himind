// 「几分钟前」「过了几秒」跟着时间走：隔一会儿重画一次。
import { useEffect, useState } from 'react';

export function useNow(every: number) {
  const [now, setNow] = useState(() => new Date());
  useEffect(() => {
    const timer = setInterval(() => setNow(new Date()), every);
    return () => clearInterval(timer);
  }, [every]);
  return now;
}

/** 从那时起过了几秒，一秒跳一下 */
export const useSeconds = (since: Date) => Math.max(0, Math.floor((useNow(1000).getTime() - since.getTime()) / 1000));
