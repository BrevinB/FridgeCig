import Foundation

/// The shared social backend (see docs/android/supabase-plan.md). The
/// publishable key is meant to ship in apps; row-level security does the gating.
enum SupabaseConfig {
    static let url: URL = {
        #if DEBUG
        // Local stack for testing: launch with -supabaseURL http://127.0.0.1:54321 -supabaseKey <key>
        if let s = UserDefaults.standard.string(forKey: "supabaseURL"), let u = URL(string: s) { return u }
        #endif
        return URL(string: "https://xxhnejegeyxyxwxfxhyq.supabase.co")!
    }()

    static let publishableKey: String = {
        #if DEBUG
        if let k = UserDefaults.standard.string(forKey: "supabaseKey") { return k }
        #endif
        return "sb_publishable_YT1rGNLmH3gfvixWRDLSlg_QRg1FDhT"
    }()
}
