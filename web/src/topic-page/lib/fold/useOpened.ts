// 页上收着的一组、一段展开没有：点进别的页再回来还是刚才那样，停的地方才不会变。
import { useState } from 'react';

const opened = new Set<string>();

export function useOpened(key: string): [boolean, () => void] {
  const [open, setOpen] = useState(() => opened.has(key));
  const toggle = () => {
    if (open) opened.delete(key);
    else opened.add(key);
    setOpen(!open);
  };
  return [open, toggle];
}
