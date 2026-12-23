"""挑Swift测试文件：条和组从源码认得全；用到的文件都带上；哪份都没用到的有人编；别份的藏起来、改得回来；和编好的对不上就报。"""
import tempfile
import unittest
from pathlib import Path

import 挑Swift测试文件 as 挑

备份 = '''import Testing
@Suite("备份（真的 restic）", .serialized) struct BackupTests {
    static func make() -> Int { 1 }
    @Test("能备份") func works() async throws { let data = 1 }
    @Test("几种大小", arguments: [
        1, 2,
    ]) func sizes(_ size: Int) {}
    #if os(macOS)
    @Test func mac() {}
    #else
    @Test func notMac() {}
    #endif
}
'''
整理 = '''import Testing
struct TidyTests {
    @Test func tidies() { _ = BackupTests.make(); FakePhone().ring() }
}
extension BackupTests {
    @Test func more() {}
}
'''
源码 = {
    'BackupTests.swift': 备份,
    'TidyTests.swift': 整理,
    'AloneTests.swift': '@Test func alone() {}\nstruct AloneTests { @Test\n    func lines() {} }\n',
    'Support/FakePhone.swift': 'struct FakePhone { func ring() {} }\nprivate let data = 2\n',
    'Support/Value+Fields.swift': 'extension JSONValue {\n    var fields: Int {\n        let data = 3\n        return data\n    }\n}\n',
    'Support/Unused.swift': 'enum Unused { case one }\n',
}


class 挑文件(unittest.TestCase):
    def setUp(self):
        self.夹 = tempfile.TemporaryDirectory()
        self.根 = Path(self.夹.name)
        for 名, 字 in 源码.items():
            (self.根 / 名).parent.mkdir(exist_ok=True)
            (self.根 / 名).write_text(字, encoding='utf-8')
        self.源码们 = 挑.读源码(self.根)

    def tearDown(self):
        self.夹.cleanup()

    def 名(self, 文件们):
        return {文件.name for 文件 in 文件们}

    def test_条和组都从源码认_写成一行的组名和圈着的也认得(self):
        组们, 在哪, 认不全 = 挑.认条(self.源码们, 'AgentTests', 'Linux')
        self.assertEqual({组: sorted(条们) for 组, 条们 in 组们.items()}, {
            'AgentTests.BackupTests': [f'AgentTests.BackupTests.{名}' for 名 in ('more', 'notMac', 'sizes', 'works')],
            'AgentTests.TidyTests': ['AgentTests.TidyTests.tidies'],
            'AgentTests.alone': ['AgentTests.alone.alone'],
        })
        self.assertEqual(self.名(在哪['AgentTests.BackupTests']), {'BackupTests.swift', 'TidyTests.swift'}, '一组写在两个文件里，两个都要')
        self.assertEqual(self.名(认不全), {'AloneTests.swift'}, '没认全的说得出来，不悄悄少跑')
        self.assertIn('AgentTests.BackupTests.mac', 挑.认条(self.源码们, 'AgentTests', 'macOS')[0]['AgentTests.BackupTests'])

    def test_只在Mac的从源码里认(self):
        圈着的 = """
struct APPTests {
    @Test("两边都跑") func both() {}
    #if os(macOS)
    // 说明
    @Test("只在 Mac", arguments: [1])
    func mac(one: Int) async throws {}
    static func helper() {}
    #else
    @Test func other() {}
    #endif
    @Test func after() {}
}
#if os(macOS)
@Suite(.serialized)
struct WholeTests {
    @Test func whole() {}
}
#endif
"""
        self.assertEqual([(组, 函数) for 组, 函数, 只在 in 挑.列条(圈着的) if 只在 == 'macOS'], [('APPTests', 'mac'), ('WholeTests', 'whole')])
        self.assertEqual([函数 for _, 函数, 只在 in 挑.列条(圈着的) if 只在 == 'Linux'], ['other'])

    def test_用到的一层层带上_同名的局部变量不算(self):
        整理的 = [文件 for 文件 in self.源码们 if 文件.name == 'TidyTests.swift']
        self.assertEqual(self.名(挑.连带(挑.谁用谁(self.源码们), 整理的)), {'TidyTests.swift', 'BackupTests.swift', 'FakePhone.swift'})
        self.assertIn('fields', 挑.给出的名字(源码['Support/Value+Fields.swift']))
        self.assertNotIn('data', 挑.给出的名字(源码['Support/Value+Fields.swift']))

    def test_每个文件都有一份编到_每组只在一份里(self):
        组们, 在哪, _ = 挑.认条(self.源码们, 'AgentTests', 'Linux')
        份们, _, 每份 = 挑.分份(组们, 在哪, self.源码们, {}, 2)
        self.assertEqual(sorted(sum(份们, [])), sorted(组们))
        self.assertEqual(set().union(*每份), set(self.源码们), '没人用的 Unused.swift 也有人编')

    def test_别份的藏起来_名单照样数得到_还能改回来(self):
        留 = {文件 for 文件 in self.源码们 if 文件.name == 'BackupTests.swift'}
        self.assertEqual(挑.只留(self.源码们, 留), 1)
        self.assertEqual([文件.name for 文件 in self.根.rglob('*.swift')], ['BackupTests.swift'])
        self.assertEqual(挑.读源码(self.根), self.源码们, '藏了以后每台机器算出来的分法还是一样')
        挑.只留(self.源码们, set(self.源码们))
        self.assertEqual(self.名(self.根.rglob('*.swift')), self.名(self.源码们))

    def test_和编好的程序对不上就报(self):
        组们 = {'AgentTests.A': ['AgentTests.A.one', 'AgentTests.A.two'], 'AgentTests.B': ['AgentTests.B.gone']}
        编出来的 = {'AgentTests.A': ['AgentTests.A.one()', 'AgentTests.A.three(_:)'], 'AgentTests.C': ['AgentTests.C.other()']}
        self.assertEqual(挑.对名单(组们, 编出来的), [
            'AgentTests.A.two：源码里有，编好的程序里没有',
            'AgentTests.A.three：编好的程序里有，照源码没认出来',
            'AgentTests.B.gone：源码里有，编好的程序里没有',
        ])


if __name__ == '__main__':
    unittest.main()
