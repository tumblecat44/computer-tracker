import Foundation
import IOKit

final class IdleDetector {
    let idleThreshold: TimeInterval = 120  // 2 minutes

    var isIdle: Bool {
        currentIdleTime() > idleThreshold
    }

    func currentIdleTime() -> TimeInterval {
        var iterator: io_iterator_t = 0
        defer { IOObjectRelease(iterator) }

        guard IOServiceGetMatchingServices(
            kIOMainPortDefault,
            IOServiceMatching("IOHIDSystem"),
            &iterator
        ) == KERN_SUCCESS else { return 0 }

        let entry = IOIteratorNext(iterator)
        defer { IOObjectRelease(entry) }
        guard entry != 0 else { return 0 }

        var dict: Unmanaged<CFMutableDictionary>?
        defer { dict?.release() }

        guard IORegistryEntryCreateCFProperties(
            entry, &dict, kCFAllocatorDefault, 0
        ) == KERN_SUCCESS else { return 0 }

        guard let cfDict = dict?.takeUnretainedValue() as NSDictionary?,
              let idleTime = cfDict["HIDIdleTime"] as? Int64
        else { return 0 }

        return Double(idleTime) / Double(NSEC_PER_SEC)
    }
}
