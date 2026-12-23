"""跑Swift规模：三台合起来一样不少、一样不重；不怕挤的先跑完，量速度的才开始；没过的怎么算。"""
import contextlib
import io
import unittest
from unittest import mock

import 跑Swift规模 as 规模


class 跑Swift规模(unittest.TestCase):
    def 跑(self, 第几, 坏=()):
        """假装起测试，记下先后；坏：这几样头几回不过，{名: 不过几回}。"""
        起过, 坏 = [], dict(坏)
        名字 = {tuple(参数): 名 for 名, (参数, _) in 规模.活.items()}

        def 起(参数, 环境=None, 写到=None):
            名 = 名字[tuple(参数)]
            起过.append((名, 写到 is not None))
            坏[名] = 坏.get(名, 0) - 1
            return 1 if 坏[名] >= 0 else 0

        with mock.patch.object(规模.起法, '起', 起), contextlib.redirect_stdout(io.StringIO()):
            return 规模.跑(第几), 起过

    def test_三台合起来一样不少一样不重(self):
        排的 = [名 for 台 in 规模.台们 for 段 in 台 for 名 in 段]
        self.assertEqual(sorted(排的), sorted(规模.活))
        跑到的 = [名 for 第几 in (1, 2, 3) for 名, _ in self.跑(第几)[1]]
        self.assertEqual(sorted(跑到的), sorted(规模.活))
        self.assertEqual(sorted(名 for 名, _ in self.跑(None)[1]), sorted(规模.活), '不分台时也一样不少')

    def test_量速度的等不怕挤的跑完(self):
        _, 起过 = self.跑(2)
        self.assertEqual([同时 for _, 同时 in 起过], [True, True, True, False])

    def test_不分台时先造好五十万条再量第一屏(self):
        名们 = [名 for 名, _ in self.跑(None)[1]]
        self.assertLess(名们.index('五十万条核对'), 名们.index('五十万条第一屏'))

    def test_没过的怎么算(self):
        self.assertEqual(self.跑(3, {'十万条列表': 1})[0], ([], ['十万条列表']), '量速度的第二回过了算偶发')
        self.assertEqual(self.跑(3, {'十万条列表': 2})[0], (['十万条列表'], []))
        self.assertEqual(self.跑(2, {'备份内存': 1})[0], (['备份内存'], []), '不怕挤的没过就是没过，不再跑')


if __name__ == '__main__':
    unittest.main()
