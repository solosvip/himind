import Foundation
import Testing
#if os(Linux)
import Glibc
#endif

/// 问话没回时印的现场（StuckSocket）：以后再碰上，靠它分得出卡在哪头
@Suite struct StuckSocketTests {
    @Test("后台那头有收到没读的，说得出是哪条、几个字节；等人来连的、别的口的不算（防：没回的那一回只印一句「没回」，又白等一次）")
    func tellsWhichEnd() {
        let table = """
          sl  local_address rem_address   st tx_queue rx_queue tr tm->when retrnsmt   uid  timeout inode
           0: 0100007F:1F90 00000000:0000 0A 00000000:00000000 00:00000000 00000000  1000        0 11 1
           1: 0100007F:C350 0100007F:1F90 01 00000000:00000000 00:00000000 00000000  1000        0 12 1
           2: 0100007F:1F90 0100007F:C350 01 00000000:00000078 00:00000000 00000000  1000        0 13 1
           3: 0100007F:1F91 0100007F:C351 01 00000000:00000001 00:00000000 00000000  1000        0 14 1
        """
        #expect(StuckSocket.ends(in: table, port: 8080) == [
            "问的这头（50000 号）连着，收到没读 0 字节、没送到 0 字节",
            "后台那头（50000 号）连着，收到没读 120 字节、没送到 0 字节",
        ])
    }

    #if os(Linux)
    @Test("真连一条、发了没人读：系统的连接表里认得出来（防：表的写法和想的不一样，一条都认不出、现场总是空的）")
    func readsTheRealTable() throws {
        let door = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0), guest = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        defer { close(door); close(guest) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let opened = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { one in
                bind(door, one, size) == 0 && listen(door, 1) == 0 && getsockname(door, one, &size) == 0 && connect(guest, one, size) == 0
            }
        }
        try #require(opened)
        try #require(send(guest, "hello", 5, 0) == 5)
        let scene = StuckSocket.scene(port: UInt16(bigEndian: address.sin_port))
        #expect(scene.contains("后台那头"), "\(scene)")
        #expect(scene.contains("收到没读 5 字节"), "\(scene)")
    }
    #endif
}
