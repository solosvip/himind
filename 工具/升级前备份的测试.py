"""升级前的数据库快照：可恢复，含 WAL，最多保留三份，不删用户另放的文件。"""
import sqlite3
import tempfile
import unittest
from pathlib import Path
from contextlib import closing

from 升级前备份 import 备份


class 升级备份测试(unittest.TestCase):
    def test_包含尚在WAL里的提交且只保留三份(self):
        with tempfile.TemporaryDirectory() as 临时:
            目录 = Path(临时) / '数据库'
            目录.mkdir()
            with closing(sqlite3.connect(目录 / '核心库.sqlite')) as 数据库:
                数据库.execute('PRAGMA journal_mode=WAL')
                数据库.execute('CREATE TABLE items (name TEXT)')
                数据库.execute("INSERT INTO items VALUES ('不能丢的收藏')")
                数据库.commit()
                留存 = 目录 / '升级前备份'
                留存.mkdir()
                用户文件 = 留存 / '升级前-我另外放的.sqlite'
                用户文件.write_text('保留')
                for _ in range(5):
                    最新 = 备份(Path(临时))
                快照 = [文件 for 文件 in 留存.glob('升级前-*.sqlite') if 文件 != 用户文件]
                self.assertEqual(len(快照), 3)
                self.assertIn(最新, 快照)
                with closing(sqlite3.connect(最新)) as 还原:
                    self.assertEqual(还原.execute('SELECT name FROM items').fetchall(), [('不能丢的收藏',)])
                    self.assertEqual(还原.execute('PRAGMA integrity_check').fetchone(), ('ok',))
                self.assertEqual(用户文件.read_text(), '保留')

    def test_第一次安装没有库时不造空数据库(self):
        with tempfile.TemporaryDirectory() as 临时:
            self.assertIsNone(备份(Path(临时)))
            self.assertEqual(list(Path(临时).iterdir()), [])


if __name__ == '__main__':
    unittest.main()
