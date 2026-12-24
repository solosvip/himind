"""挑Swift测试文件：条和组从源码认得全；用到的文件都带上，借来的只留小工具；哪份都没用到的有人编；别份的藏起来、改得回来；和编好的对不上就报。"""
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
        整理的 = {文件 for 文件 in self.源码们 if 文件.name == 'TidyTests.swift'}
        self.assertEqual(self.名(挑.连带(挑.谁用谁(self.源码们), 整理的)), {'BackupTests.swift', 'FakePhone.swift'})
        self.assertEqual(挑.给出的名字(源码['Support/Value+Fields.swift']), (set(), {('fields', 'JSONValue')}))

    def 带上(self, 几个文件, 要的):
        源码们 = {Path(名): 字 for 名, 字 in 几个文件.items()}
        return self.名(挑.连带(挑.谁用谁(源码们), {Path(要的)}))

    def test_注释里提到的不算用到_网址后面的照样算(self):
        几个 = {
            'Desk.swift': '// 怎么比另有 CompareTests\nstruct Desk {}  // 见 CompareTests\n',
            'Page.swift': 'struct Page { let at = "https://a.example/x"; let desk = Desk() }\n',
            'CompareTests.swift': 'struct CompareTests {}\n',
        }
        self.assertEqual(self.带上(几个, 'Desk.swift'), set(), '防：帮手文件一句注释，七台都去编那份检查')
        self.assertEqual(self.带上(几个, 'Page.swift'), {'Desk.swift'}, '一行里网址后面的不能当注释丢掉')

    def test_给自己写的类型加的_碰到那个类型才带_名字撞上不算(self):
        几个 = {
            'Agent.swift': 'final class TestAgent {}\nfunc makeAgent() -> TestAgent { TestAgent() }\n',
            'Agent+Talk.swift': 'extension TestAgent {\n    func done() {}\n}\n',
            'TalkTests.swift': 'struct TalkTests { func a() { let one = makeAgent(); one.done() } }\n',
            'OtherTests.swift': 'struct OtherTests { func a() { var done = false } }\n',
        }
        self.assertEqual(self.带上(几个, 'TalkTests.swift'), {'Agent.swift', 'Agent+Talk.swift'}, '没写出 TestAgent 也要带：一层层碰到了它')
        self.assertEqual(self.带上(几个, 'OtherTests.swift'), set())

    def test_扩展里看不见名字的几样_写了那个类型就带(self):
        for 加的 in ('extension Desk: Sendable {}', 'extension Desk {\n    init(_ n: Int) { self.init() }\n}',
                     'extension Desk {\n    static func == (a: Desk, b: Desk) -> Bool { true }\n}'):
            几个 = {'Desk.swift': 'struct Desk {}\n', 'Desk+More.swift': 加的 + '\n', 'DeskTests.swift': 'let one = Desk()\n'}
            self.assertEqual(self.带上(几个, 'DeskTests.swift'), {'Desk.swift', 'Desk+More.swift'}, 加的)

    def test_扩展里写的类型_写在一行里的扩展_都认得(self):
        几个 = {
            'DeskTests.swift': 'struct DeskTests {}\nextension DeskTests {\n    struct Lamp {}\n}\n',
            'LampTests.swift': 'func a() { _ = DeskTests.Lamp() }\n',
            'Text+Short.swift': 'extension String { var short: String { self } }\n',
            'ShortTests.swift': 'func b() { _ = "一句".short }\n',
        }
        self.assertEqual(挑.给出的名字(几个['DeskTests.swift']), ({'DeskTests'}, {('Lamp', 'DeskTests')}))
        self.assertEqual(self.带上(几个, 'LampTests.swift'), {'DeskTests.swift'})
        self.assertEqual(self.带上(几个, 'ShortTests.swift'), {'Text+Short.swift'})

    def test_借来的只要它的小工具_里头的测试用到的不跟着带(self):
        几个 = {
            'BackupTests.swift': 'struct BackupTests {\n    static func make() -> Int { Pen.write() }\n    @Test func works() { _ = DeskTests.lamp() }\n}\n',
            'DeskTests.swift': 'struct DeskTests { static func lamp() {} }\n',
            'Pen.swift': 'enum Pen { static func write() -> Int { 1 } }\n',
            'TidyTests.swift': 'struct TidyTests {\n    @Test func tidies() { _ = BackupTests.make() }\n}\n',
        }
        self.assertEqual(self.带上(几个, 'TidyTests.swift'), {'BackupTests.swift', 'Pen.swift'}, '防：一份借一份，一带就是一长串')
        self.assertEqual(self.带上(几个, 'BackupTests.swift'), {'DeskTests.swift', 'Pen.swift'}, '轮到它自己跑，里头的测试用到的都要')

    def test_摘掉测试_别的一字不动_行号不变(self):
        原样 = '''struct BackupTests {
    static let text = """
    @Test 这是说明里的字
    }
    """
    /// 说明
    @Test("写在一行里") func one() { #expect(Self.text.isEmpty) }  // 顺手
    static func make() -> Int { 1 }

    @Test("几种大小", arguments: [
        1, 2,
    ] as [Int]) func sizes(_ size: Int) {
        let words = """
        {
    }
        """
        if size > 1 {
        }
    }
    @Test("说明在上一行")
    func spread(
        a: Int
    ) async throws {
    }

    struct Lamp {}
}
@Test func alone() {
}
let after = 1
'''
        摘完 = 挑.只剩小工具(原样)
        self.assertEqual(摘完.count('\n'), 原样.count('\n'))
        self.assertEqual([行 for 行 in 摘完.split('\n') if 行.strip()], [
            'struct BackupTests {', '    static let text = """', '    @Test 这是说明里的字', '    }', '    """', '    /// 说明',
            '    static func make() -> Int { 1 }', '    struct Lamp {}', '}', 'let after = 1'])
        self.assertEqual(摘完.split('\n').index('let after = 1'), 原样.split('\n').index('let after = 1'))

    def test_真的那几百份_摘完一条测试都不剩_没有测试的一字不动(self):
        源码们 = 挑.读源码(Path(__file__).resolve().parent.parent / 'app/Tests/AgentTests')
        self.assertGreater(len(源码们), 200)
        for 文件, 源码 in 源码们.items():
            摘完 = 挑.只剩小工具(源码)
            self.assertEqual(挑.列条(摘完), [], 文件.name)
            self.assertEqual(摘完.count('\n'), 源码.count('\n'), 文件.name)
            if not 挑.列条(源码):
                self.assertEqual(摘完, 源码, 文件.name)

    def test_每个文件都有一份编到_每组只在一份里(self):
        组们, 在哪, _ = 挑.认条(self.源码们, 'AgentTests', 'Linux')
        份们, _, 每份 = 挑.分份(组们, 在哪, self.源码们, {}, 2)
        self.assertEqual(sorted(sum(份们, [])), sorted(组们))
        self.assertEqual(set().union(*(整 | 小 for 整, 小 in 每份)), set(self.源码们), '没人用的 Unused.swift 也有人编')
        for 份, (整份的, 小份的) in zip(份们, 每份):
            self.assertLessEqual(set().union(*(在哪[组] for 组 in 份)), 整份的, '要跑的那几份得是整份的，不然那几条悄悄没了')
            self.assertFalse(整份的 & 小份的)

    def test_别份的藏起来_借来的只留小工具_名单照样数得到_还能改回来(self):
        按名 = {文件.name: 文件 for 文件 in self.源码们}
        self.assertEqual(挑.只留(self.源码们, {按名['TidyTests.swift']}, {按名['BackupTests.swift'], 按名['FakePhone.swift']}), 3)
        self.assertEqual(self.名(self.根.rglob('*.swift')), {'TidyTests.swift', 'BackupTests.swift', 'FakePhone.swift'})
        借来的 = 按名['BackupTests.swift'].read_text(encoding='utf-8')
        self.assertIn('static func make()', 借来的)
        self.assertNotIn('@Test', 借来的)
        self.assertEqual([挑.摘过(按名[名]) for 名 in ('BackupTests.swift', 'FakePhone.swift', 'TidyTests.swift')], [True, False, False])
        self.assertEqual(挑.读源码(self.根), self.源码们, '藏了、摘了以后每台机器算出来的分法还是一样')
        # 换一份：摘过的变整份，整份的藏起来，藏着的变借来的
        挑.只留(self.源码们, {按名['BackupTests.swift']}, {按名['TidyTests.swift']})
        self.assertEqual(self.名(self.根.rglob('*.swift')), {'BackupTests.swift', 'TidyTests.swift'})
        self.assertEqual(按名['BackupTests.swift'].read_text(encoding='utf-8'), 备份)
        self.assertEqual(挑.读源码(self.根), self.源码们)
        挑.只留(self.源码们, set(self.源码们), set())
        self.assertEqual({文件.relative_to(self.根).as_posix(): 文件.read_text(encoding='utf-8') for 文件 in self.根.rglob('*.swift*')}, 源码)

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
