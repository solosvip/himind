// 跟着 GitHub 星标那几条怎么发（GitHub这条线第 07 张）。shell.ts 把它要的两样（要一回、改一回）交过来。
import {
  parseStarLog,
  parseStars,
  STARS_KEY_PATH,
  STARS_LOG_PATH,
  STARS_LOOK_PATH,
  STARS_PATH,
  STARS_REMOVE_PATH,
  STARS_START_PATH,
  STARS_USER_PATH,
  type StarsApi,
} from './starsProtocol';
import type { PhoneWire } from './phoneApi';

export type { StarsApi };

export function starsApi({ get, send }: Pick<PhoneWire, 'get' | 'send'>): StarsApi {
  const post = (path: string, body: unknown) => send('POST', path, body, parseStars, 'GitHub 星标');
  return {
    read: () => get(STARS_PATH, [], parseStars, 'GitHub 星标'),
    turn: (on) => send('PUT', STARS_PATH, { on }, parseStars, 'GitHub 星标'),
    follow: (user) => post(STARS_USER_PATH, { user }),
    start: (all) => post(STARS_START_PATH, { all }),
    look: () => post(STARS_LOOK_PATH, {}),
    setKey: (key) => post(STARS_KEY_PATH, { key }),
    remove: () => post(STARS_REMOVE_PATH, {}),
    log: () => get(STARS_LOG_PATH, [], parseStarLog, '同步记录'),
  };
}
