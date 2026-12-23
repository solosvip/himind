// 「几分钟前」跟着时间走：隔一会儿重画一次。
import { useEffect, useState } from 'react';

export function useNow(every: number) {
  const [now, setNow] = useState(() => new Date());
  useEffect(() => {
    const timer = setInterval(() => setNow(new Date()), every);
    return () => clearInterval(timer);
  }, [every]);
  return now;
}
