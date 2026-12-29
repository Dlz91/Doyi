import Darwin
import Foundation

/// Only the process owned by this login is eligible. No privileged fallback or process-name signals.
struct UserLaunchServices: Equatable, Sendable {
    let pid: pid_t
    let seconds: UInt64
    let microseconds: UInt64

    static func current() -> Self? {
        let uid = getuid()
        guard uid != 0, uid == geteuid() else { return nil }
        let bytes = proc_listpids(UInt32(PROC_UID_ONLY), uid, nil, 0)
        guard bytes > 0 else { return nil }
        let stride = MemoryLayout<pid_t>.stride
        var pids = [pid_t](repeating: 0, count: Int(bytes) / stride + 32)
        let capacity = Int32(pids.count * stride)
        let count = proc_listpids(UInt32(PROC_UID_ONLY), uid, &pids, capacity)
        guard count > 0, count < capacity else { return nil }
        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        var match: Self?
        for pid in pids.prefix(Int(count) / stride) where pid > 1 {
            guard proc_pidpath(pid, &path, UInt32(path.count)) > 0,
                path.withUnsafeBufferPointer({ String(cString: $0.baseAddress!) }) == "/usr/libexec/lsd"
            else { continue }
            var info = proc_bsdinfo()
            let size = Int32(MemoryLayout<proc_bsdinfo>.size)
            guard match == nil, proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size,
                info.pbi_uid == uid, info.pbi_ruid == uid, info.pbi_pid == UInt32(pid)
            else { return nil }
            match = Self(pid: pid, seconds: info.pbi_start_tvsec, microseconds: info.pbi_start_tvusec)
        }
        return match
    }

    func terminate() throws {
        guard pid > 1, Self.current() == self, kill(pid, SIGTERM) == 0 else { throw RemovalFailure.restart }
    }
}
