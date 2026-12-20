package co.brevinb.fridgecig.social

import co.brevinb.fridgecig.BuildConfig

/**
 * The shared social backend (see docs/android/supabase-plan.md). The publishable
 * key is meant to ship in apps; row-level security does the gating.
 * `-PsupabaseUrl` / `-PsupabaseKey` point a build at a local stack instead.
 */
object SupabaseConfig {
    val URL: String = BuildConfig.SUPABASE_URL_OVERRIDE.ifEmpty { "https://xxhnejegeyxyxwxfxhyq.supabase.co" }
    val PUBLISHABLE_KEY: String = BuildConfig.SUPABASE_KEY_OVERRIDE.ifEmpty { "sb_publishable_YT1rGNLmH3gfvixWRDLSlg_QRg1FDhT" }
}
