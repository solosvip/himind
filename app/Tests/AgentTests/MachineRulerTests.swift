import Testing

/// 尺子怎么折算上限：放宽只跟着机器走，放到头就说量不准，不会一直放下去
struct MachineRulerTests {
    @Test("机器和平时一样快、比平时还快：上限照旧", arguments: [1.0, 0.5])
    func usualMachine(times: Double) {
        #expect(MachineRuler.judge(400, limit: 400, ruler: MachineRuler.usual * times) == .fine)
        #expect(MachineRuler.judge(401, limit: 400, ruler: MachineRuler.usual * times) == .slow(limit: 400))
    }

    @Test("机器慢一半：上限也放一半，再超就是代码慢了")
    func slowMachine() {
        #expect(MachineRuler.judge(590, limit: 400, ruler: MachineRuler.usual * 1.5) == .fine)
        guard case .slow(let limit) = MachineRuler.judge(610, limit: 400, ruler: MachineRuler.usual * 1.5) else {
            Issue.record("超了折算后的上限，要算代码慢了")
            return
        }
        #expect(abs(limit - 600) < 0.001)
    }

    @Test("机器慢到两倍以上：上限只放到两倍；还超就说量不准，没超的照样算过")
    func tooSlowMachine() {
        #expect(MachineRuler.judge(790, limit: 400, ruler: MachineRuler.usual * 3) == .fine)
        guard case .unsure(let times) = MachineRuler.judge(810, limit: 400, ruler: MachineRuler.usual * 3) else {
            Issue.record("机器慢过头了，不能算代码慢")
            return
        }
        #expect(abs(times - 3) < 0.001)
    }

    @Test("尺子真量得出数")
    func measures() throws {
        #expect(try MachineRuler().measure() > 0)
    }
}
