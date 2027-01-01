import Foundation
import SwiftData

/// Debug screenshot helper: `-GarageLimitationFlags knees,shoulders` stores those flags after seed.
enum LimitationScreenshot {
    static func applyIfNeeded(context: ModelContext) {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-GarageLimitationFlags"),
              args.indices.contains(idx + 1) else { return }
        let flags = LimitationFlag.parse(args[idx + 1])
        guard let settings = try? WorkoutPlanWriter.fetchSettings(context: context) else { return }
        settings.limitationFlags = flags
        try? context.save()
        #endif
    }
}
