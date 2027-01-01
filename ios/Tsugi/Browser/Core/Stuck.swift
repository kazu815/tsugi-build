#if targetEnvironment(simulator)
import Foundation
import MachO
import Darwin

/// For the tests: what the main thread stands in while it doesn't answer. It is stopped for a moment and
/// its frames are read from the outside.
enum Stuck {
    nonisolated(unsafe) private static var main = thread_t(0)
    nonisolated(unsafe) private static var beat = DispatchTime.now()
    private static let lock = NSLock()

    @MainActor static func watch() {
        guard main == 0 else { return }
        main = mach_thread_self()
        let t = Thread {
            var looks = 0
            while looks < 12 {
                Thread.sleep(forTimeInterval: 3)
                DispatchQueue.main.async { lock.withLock { beat = .now() } }
                // What was told last is read first: told in between, it would be later than now.
                let heard = lock.withLock { beat.uptimeNanoseconds }
                let late = Double(DispatchTime.now().uptimeNanoseconds - heard) / 1e9
                guard late > 9 else { continue }
                looks += 1
                let said = "== \(Date.now) main thread late \(Int(late))\n" + frames().joined(separator: "\n") + "\n"
                let f = "/tmp/tsugi-shots/stuck.txt"
                let was = (try? String(contentsOfFile: f, encoding: .utf8)) ?? ""
                try? (was + said).write(toFile: f, atomically: true, encoding: .utf8)
                Thread.sleep(forTimeInterval: 6)
            }
        }
        t.qualityOfService = .userInteractive
        t.start()
    }

    private static func frames() -> [String] {
        var at = [UInt](repeating: 0, count: 64), n = 0
        #if arch(arm64)
        var s = arm_thread_state64_t()
        let size = MemoryLayout<arm_thread_state64_t>.size / MemoryLayout<natural_t>.size
        var c = mach_msg_type_number_t(size)
        guard thread_suspend(main) == KERN_SUCCESS else { return ["can't be stopped"] }
        let ok = withUnsafeMutablePointer(to: &s) { $0.withMemoryRebound(to: natural_t.self, capacity: size) { thread_get_state(main, ARM_THREAD_STATE64, $0, &c) } }
        if ok == KERN_SUCCESS {
            at[0] = UInt(s.__pc); at[1] = UInt(s.__lr); n = 2
            var fp = UInt(s.__fp), pair = (UInt(0), UInt(0)), got = vm_size_t(0)
            while n < 64, fp > 4096, fp % 8 == 0 {
                let r = withUnsafeMutablePointer(to: &pair) { vm_read_overwrite(task_self_trap(), vm_address_t(fp), 16, vm_address_t(UInt(bitPattern: $0)), &got) }
                guard r == KERN_SUCCESS, pair.1 > 4096 else { break }
                at[n] = pair.1 & 0x7f_ffff_ffff; n += 1
                guard pair.0 > fp else { break }
                fp = pair.0
            }
        }
        thread_resume(main)
        #endif
        return at.prefix(n).map { a in
            var i = Dl_info()
            guard dladdr(UnsafeRawPointer(bitPattern: a), &i) != 0 else { return String(a, radix: 16) }
            let lib = i.dli_fname.map { String(cString: $0).split(separator: "/").last.map(String.init) ?? "" } ?? "?"
            return lib + " " + (i.dli_sname.map { String(cString: $0).prefix(140).description } ?? "+" + String(a - UInt(bitPattern: i.dli_fbase), radix: 16))
        }
    }
}
#endif
