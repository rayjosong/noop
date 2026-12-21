package com.noop.ui

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color

// MARK: - PaletteTokens — the per-scheme colour set behind `object Palette`
//
// Compose has no OS-dynamic colour (unlike iOS UIColor(light:dark:)), so the light theme is built
// the same way conceptually: ONE set of colour tokens, swapped wholesale per scheme. `Palette.active`
// is snapshot state, so every `Palette.X` read (in a composable OR a Canvas DrawScope) re-resolves
// automatically when the theme flips — ZERO call-site changes across the ~1,740 references.
//
// Dark values mirror StrandPalette.swift's dark; light values are the approved "Warm Paper" set
// (docs/superpowers/specs/2026-06-16-light-theme-design.md). Names/order match the Swift palette.

data class PaletteTokens(
    val surfaceBase: Color,
    val surfaceRaised: Color,
    val surfaceOverlay: Color,
    val surfaceInset: Color,
    val hairline: Color,
    val hairlineStrong: Color,
    val textPrimary: Color,
    val textSecondary: Color,
    val textTertiary: Color,
    val glowAmbient: Color,
    val accent: Color,
    val accentHover: Color,
    val accentMuted: Color,
    val focusRing: Color,
    val recovery000: Color,
    val recovery030: Color,
    val recovery055: Color,
    val recovery078: Color,
    val recovery100: Color,
    val strain000: Color,
    val strain033: Color,
    val strain066: Color,
    val strain100: Color,
    val sleepAwake: Color,
    val sleepLight: Color,
    val sleepDeep: Color,
    val sleepREM: Color,
    val zone1: Color,
    val zone2: Color,
    val zone3: Color,
    val zone4: Color,
    val zone5: Color,
    val statusPositive: Color,
    val statusWarning: Color,
    val statusCritical: Color,
    val metricCyan: Color,
    val metricPurple: Color,
    val metricAmber: Color,
    val metricRose: Color,
    val chargeColor: Color,
    val chargeDeep: Color,
    val chargeBright: Color,
    val chargeGlow: Color,
    val effortColor: Color,
    val effortDeep: Color,
    val effortBright: Color,
    val effortGlow: Color,
    val restColor: Color,
    val restDeep: Color,
    val restBright: Color,
    val restGlow: Color,
    val stressColor: Color,
    val stressDeep: Color,
    val stressBright: Color,
    val stressGlow: Color,
    val scenicCenter: Color,
    val scenicEdge: Color,
    val scenicStar: Color,
    val cardFillTop: Color,
    val cardFillBottom: Color,
    val gold: Color,
    val goldLight: Color,
    val goldDeep: Color,
    val goldDeepText: Color,
    val signalYellow: Color,
    val titaniumTop: Color,
    val titaniumMid: Color,
    val titaniumLow: Color,
    val titaniumDeep: Color,
    // The bright gauge-tip / sparkline-head core: white reads as a highlight on dark; on light it
    // would vanish into the white card, so it flips to a deep ink (crisp centre on the coloured bead).
    val tipCore: Color,
    // #1160/#1161: the Liquid hero card surface (Today's Charge/Effort/Rest vessel + every screen's hero).
    // Pinned near-black in DARK; in LIGHT it flips to a frosted white so the hero fits in with the other
    // cards instead of reading as a broken dark block (was a raw literal inlined in 11 screens). heroBorder
    // + heroLabel flip with it so the edge stays subtle and the source-badge text stays readable in both.
    val heroFill: Color,
    val heroBorder: Color,
)

// WHOOP-reset dark palette (gold killed 2026-06-22). Values match StrandPalette.swift's DARK
// Titanium column byte-for-byte: blue-grey canvas, WHOOP red→yellow→green recovery, green Charge,
// blue Effort, slate Rest, amber Stress. NO gold anywhere — accent/gold tokens point to WHOOP blue.
val DarkTokens = PaletteTokens(
    surfaceBase = Color(0xFF121519), surfaceRaised = Color(0xFF1A1E24), surfaceOverlay = Color(0xFF22272F),
    surfaceInset = Color(0xFF22272F), hairline = Color(0xFF2C323B), hairlineStrong = Color(0xFF3A414D),
    textPrimary = Color(0xFFEDF0F3), textSecondary = Color(0xFF969EA9), textTertiary = Color(0xFF7C8590),
    glowAmbient = Color(0xFF1B3B31),
    accent = Color(0xFF3CD49A), accentHover = Color(0xFF5FE3B0), accentMuted = Color(0xFF1B3B31), focusRing = Color(0xFF3CD49A),
    recovery000 = Color(0xFFFF6B5E), recovery030 = Color(0xFFF08C42), recovery055 = Color(0xFFE8B84B),
    recovery078 = Color(0xFF5FE3B0), recovery100 = Color(0xFF3CD49A),
    strain000 = Color(0xFFF5C08A), strain033 = Color(0xFFF0A35E), strain066 = Color(0xFFF08C42), strain100 = Color(0xFFD96F2E),
    sleepAwake = Color(0xFFF08C42), sleepLight = Color(0xFF64748B), sleepDeep = Color(0xFF2E7D52), sleepREM = Color(0xFF7FB69A),
    zone1 = Color(0xFF94A3B8), zone2 = Color(0xFF3CD49A), zone3 = Color(0xFFE8B84B), zone4 = Color(0xFFF08C42), zone5 = Color(0xFFFF6B5E),
    statusPositive = Color(0xFF3CD49A), statusWarning = Color(0xFFF08C42), statusCritical = Color(0xFFFF6B5E),
    metricCyan = Color(0xFF7FB3C8), metricPurple = Color(0xFF94A3B8), metricAmber = Color(0xFFF08C42), metricRose = Color(0xFFFF6B5E),
    chargeColor = Color(0xFF3CD49A), chargeDeep = Color(0xFF1B3B31), chargeBright = Color(0xFF5FE3B0), chargeGlow = Color(0xFF3CD49A),
    effortColor = Color(0xFFF08C42), effortDeep = Color(0xFF3B281B), effortBright = Color(0xFFF5C08A), effortGlow = Color(0xFFF08C42),
    restColor = Color(0xFF7FB69A), restDeep = Color(0xFF1B3B31), restBright = Color(0xFFA8CBB5), restGlow = Color(0xFF7FB69A),
    stressColor = Color(0xFFE8B84B), stressDeep = Color(0xFF3CD49A), stressBright = Color(0xFFFF6B5E), stressGlow = Color(0xFFE8B84B),
    scenicCenter = Color(0xFF1A1E24), scenicEdge = Color(0xFF121519), scenicStar = Color(0xFF969EA9),
    cardFillTop = Color(0xFF1A1E24), cardFillBottom = Color(0xFF161A20),
    gold = Color(0xFF2E9E6B), goldLight = Color(0xFF3CD49A), goldDeep = Color(0xFF176643),
    goldDeepText = Color(0xFFFFFFFF), signalYellow = Color(0xFFE8B84B),
    titaniumTop = Color(0xFFF1F3F5), titaniumMid = Color(0xFFC9CFD4), titaniumLow = Color(0xFF969DA4), titaniumDeep = Color(0xFF6B737B),
    tipCore = Color(0xFFFFFFFF),
    heroFill = Color(0xFF1A1E24), heroBorder = Color(0xFF2C323B),
)

val LightTokens = PaletteTokens(
    surfaceBase = Color(0xFFF4F5F6), surfaceRaised = Color(0xFFFFFFFF), surfaceOverlay = Color(0xFFFFFFFF),
    surfaceInset = Color(0xFFEBEDF0), hairline = Color(0xFFDFE2E6), hairlineStrong = Color(0xFFC9CED6),
    textPrimary = Color(0xFF17191C), textSecondary = Color(0xFF434850), textTertiary = Color(0xFF6B7280),
    glowAmbient = Color(0xFFD9EDE4),
    accent = Color(0xFF176643), accentHover = Color(0xFF2E7D52), accentMuted = Color(0xFFD9EDE4), focusRing = Color(0xFF176643),
    recovery000 = Color(0xFFB42318), recovery030 = Color(0xFFC05621), recovery055 = Color(0xFFB7791F),
    recovery078 = Color(0xFF2E7D52), recovery100 = Color(0xFF176643),
    strain000 = Color(0xFFC98A4B), strain033 = Color(0xFFB06E28), strain066 = Color(0xFF9E520A), strain100 = Color(0xFF7C3F06),
    sleepAwake = Color(0xFFD97706), sleepLight = Color(0xFF94A3B8), sleepDeep = Color(0xFF14532D), sleepREM = Color(0xFF5F8A6E),
    zone1 = Color(0xFF828D9B), zone2 = Color(0xFF176643), zone3 = Color(0xFFB7791F), zone4 = Color(0xFFC05621), zone5 = Color(0xFFB42318),
    statusPositive = Color(0xFF176643), statusWarning = Color(0xFF9E520A), statusCritical = Color(0xFFB42318),
    metricCyan = Color(0xFF3E6B7E), metricPurple = Color(0xFF5F6B7A), metricAmber = Color(0xFF9E520A), metricRose = Color(0xFFB42318),
    chargeColor = Color(0xFF176643), chargeDeep = Color(0xFF14532D), chargeBright = Color(0xFF2E7D52), chargeGlow = Color(0xFF176643),
    effortColor = Color(0xFF9E520A), effortDeep = Color(0xFF7C3F06), effortBright = Color(0xFFC98A4B), effortGlow = Color(0xFF9E520A),
    restColor = Color(0xFF3E5C4B), restDeep = Color(0xFF14532D), restBright = Color(0xFF7FA98C), restGlow = Color(0xFF3E5C4B),
    stressColor = Color(0xFFB7791F), stressDeep = Color(0xFF176643), stressBright = Color(0xFFB42318), stressGlow = Color(0xFFB7791F),
    scenicCenter = Color(0xFFF4F5F6), scenicEdge = Color(0xFFEBEDF0), scenicStar = Color(0xFFC9CED6),
    cardFillTop = Color(0xFFFFFFFF), cardFillBottom = Color(0xFFFFFFFF),
    gold = Color(0xFF176643), goldLight = Color(0xFF2E7D52), goldDeep = Color(0xFF14532D),
    goldDeepText = Color(0xFFFFFFFF), signalYellow = Color(0xFFB7791F),
    titaniumTop = Color(0xFFDDE1E6), titaniumMid = Color(0xFFBBC2C9), titaniumLow = Color(0xFF98A0A8), titaniumDeep = Color(0xFF6B737B),
    tipCore = Color(0xFF17191C),
    heroFill = Color(0xFFFFFFFF), heroBorder = Color(0xFFDFE2E6),
)

// MARK: - Chart style (data-viz colour mode) + the Classic throwback ramps

enum class ChartStyle(val storageValue: String, val label: String) {
    TITANIUM("titanium", "Titanium"),
    CLASSIC("classic", "Classic");

    companion object {
        fun fromStorage(raw: String?): ChartStyle = entries.firstOrNull { it.storageValue == raw } ?: CLASSIC
    }
}

/** How a custom background image is scaled to the screen (#custom-background). [storageValue] is
 *  byte-identical to the iOS `BackgroundFillMode` rawValue so the pref reads the same on both
 *  platforms: fill → aspect-crop, fit → aspect-fit, stretch → no-aspect fill, tile → repeat. Labels
 *  are localized at the Settings call site (not in the enum), so no hardcoded UI literal lives here. */
enum class BackgroundFillMode(val storageValue: String) {
    FILL("fill"),
    FIT("fit"),
    STRETCH("stretch"),
    TILE("tile");

    companion object {
        /** Tolerant parse — an unknown/legacy rawValue falls back to [FILL] (the default). */
        fun fromStorage(raw: String?): BackgroundFillMode =
            entries.firstOrNull { it.storageValue == raw } ?: FILL
    }
}

/** Chart-colour preference, persisted in `noop_prefs` and mirrored in snapshot state so a flip
 *  re-colours every gauge/chart live (the Palette ramp accessors read [ChartStylePrefs.style]). */
object ChartStylePrefs {
    private const val FILE = "noop_prefs"
    private const val KEY = "chart.style"
    private fun prefs(ctx: Context): SharedPreferences =
        ctx.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    var style by mutableStateOf(ChartStyle.CLASSIC)
        private set

    fun load(ctx: Context) {
        style = ChartStyle.fromStorage(prefs(ctx).getString(KEY, ChartStyle.CLASSIC.storageValue))
    }

    fun set(ctx: Context, value: ChartStyle) {
        style = value
        prefs(ctx).edit().putString(KEY, value.storageValue).apply()
    }
}

/** The Classic (throwback) data ramps — light/dark tuned. Picked by the Palette accessors when
 *  ChartStylePrefs.style == CLASSIC. Surfaces/text/accent are never classic — only data encodings. */
data class ClassicRamp(
    val recovery: List<Pair<Float, Color>>,
    val strain: List<Pair<Float, Color>>,
    val stress: List<Pair<Float, Color>>,
    val sleepAwake: Color, val sleepLight: Color, val sleepDeep: Color, val sleepREM: Color,
    val zone1: Color, val zone2: Color, val zone3: Color, val zone4: Color, val zone5: Color,
    val statusPositive: Color, val statusWarning: Color, val statusCritical: Color,
    val metricCyan: Color, val metricPurple: Color, val metricAmber: Color, val metricRose: Color,
    val chargeColor: Color, val chargeDeep: Color, val chargeBright: Color,
    val effortColor: Color, val effortDeep: Color, val effortBright: Color,
    val restColor: Color, val restDeep: Color, val restBright: Color,
    val stressColor: Color, val stressDeep: Color, val stressBright: Color,
)

val ClassicDark = ClassicRamp(
    recovery = listOf(0.0f to Color(0xFFFF6B5E), 0.30f to Color(0xFFF08C42), 0.55f to Color(0xFFE8B84B), 0.78f to Color(0xFF5FE3B0), 1.0f to Color(0xFF3CD49A)),
    strain = listOf(0.0f to Color(0xFFF5C08A), 0.33f to Color(0xFFF0A35E), 0.66f to Color(0xFFF08C42), 1.0f to Color(0xFFD96F2E)),
    stress = listOf(0.0f to Color(0xFF00F19F), 0.5f to Color(0xFFFFD700), 1.0f to Color(0xFFFF3B30)),
    sleepAwake = Color(0xFFC9CCD6), sleepLight = Color(0xFF6FA8E8), sleepDeep = Color(0xFF2A4C8F), sleepREM = Color(0xFF8E6FD6),
    zone1 = Color(0xFF9AA7B5), zone2 = Color(0xFF00F19F), zone3 = Color(0xFFFFD700), zone4 = Color(0xFFEE8B3C), zone5 = Color(0xFFFF3B30),
    statusPositive = Color(0xFF00F19F), statusWarning = Color(0xFFFFD700), statusCritical = Color(0xFFFF3B30),
    metricCyan = Color(0xFF3FA9C9), metricPurple = Color(0xFF8E6FD6), metricAmber = Color(0xFFFFD700), metricRose = Color(0xFFFF3B30),
    chargeColor = Color(0xFF00F19F), chargeDeep = Color(0xFF0B9D62), chargeBright = Color(0xFF6BF0B4),
    effortColor = Color(0xFF4A90E2), effortDeep = Color(0xFF0093E7), effortBright = Color(0xFF7FB2E8),
    restColor = Color(0xFF6FA8E8), restDeep = Color(0xFF2A4C8F), restBright = Color(0xFF8E6FD6),
    stressColor = Color(0xFFFFD700), stressDeep = Color(0xFF00F19F), stressBright = Color(0xFFFF3B30),
)

val ClassicLight = ClassicRamp(
    recovery = listOf(0.0f to Color(0xFFB42318), 0.30f to Color(0xFFC05621), 0.55f to Color(0xFFB7791F), 0.78f to Color(0xFF2E7D52), 1.0f to Color(0xFF176643)),
    strain = listOf(0.0f to Color(0xFFC98A4B), 0.33f to Color(0xFFB06E28), 0.66f to Color(0xFF9E520A), 1.0f to Color(0xFF7C3F06)),
    stress = listOf(0.0f to Color(0xFF2E9E4F), 0.5f to Color(0xFFCFA528), 1.0f to Color(0xFFCB3A2F)),
    sleepAwake = Color(0xFF8C95A3), sleepLight = Color(0xFF3A80D6), sleepDeep = Color(0xFF203E73), sleepREM = Color(0xFF6A4FC0),
    zone1 = Color(0xFF828D9B), zone2 = Color(0xFF2E9E4F), zone3 = Color(0xFFCFA528), zone4 = Color(0xFFD87328), zone5 = Color(0xFFCB3A2F),
    statusPositive = Color(0xFF2E9E4F), statusWarning = Color(0xFFCFA528), statusCritical = Color(0xFFCB3A2F),
    metricCyan = Color(0xFF2E92B4), metricPurple = Color(0xFF6A4FC0), metricAmber = Color(0xFFCFA528), metricRose = Color(0xFFCB3A2F),
    chargeColor = Color(0xFF2E9E4F), chargeDeep = Color(0xFF207A3C), chargeBright = Color(0xFF5FBE6E),
    effortColor = Color(0xFF3A74C4), effortDeep = Color(0xFF284F9C), effortBright = Color(0xFF5E92D6),
    restColor = Color(0xFF3A80D6), restDeep = Color(0xFF203E73), restBright = Color(0xFF6A4FC0),
    stressColor = Color(0xFFCFA528), stressDeep = Color(0xFF2E9E4F), stressBright = Color(0xFFCB3A2F),
)

// MARK: - Appearance preference (System / Light / Dark)

enum class AppearanceMode(val storageValue: String, val label: String) {
    SYSTEM("system", "System"),
    LIGHT("light", "Light"),
    DARK("dark", "Dark");

    companion object {
        fun fromStorage(raw: String?): AppearanceMode =
            entries.firstOrNull { it.storageValue == raw } ?: SYSTEM
    }
}

/**
 * How heavy the numeral over a gauge is drawn (#2346).
 *
 * `BOLD` is the shipped look and stays the default, so nothing moves for anyone who does not ask. `SOFT`
 * drops to `NoopType.number`'s own default weight, which is what every other number in the app uses.
 *
 * Named for the effect rather than a font weight: the reporter asked for "softer", and the two platforms
 * reach it through different weight vocabularies. Twin of the Apple `GaugeNumeralStyle`.
 */
enum class GaugeNumeralStyle(val storageValue: String) {
    BOLD("bold"),
    SOFT("soft");

    companion object {
        fun fromStorage(raw: String?): GaugeNumeralStyle =
            entries.firstOrNull { it.storageValue == raw } ?: BOLD
    }
}

/** Theme preference, persisted in `noop_prefs` and mirrored in snapshot state so the toggle is live.
 *  [load] is called once from MainActivity before first composition (no flash); [set] writes + flips. */
object AppearancePrefs {
    private const val FILE = "noop_prefs"
    private const val KEY = "theme.appearance"
    private const val GAUGE_KEY = "appearance.gaugeNumerals"

    private fun prefs(ctx: Context): SharedPreferences =
        ctx.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    /** Live appearance mode read by NoopTheme; defaults to System until [load] runs. */
    var mode by mutableStateOf(AppearanceMode.SYSTEM)
        private set

    /**
     * Gauge numeral weight (#2346). Deliberately NOT in the `.noopbak` whitelist, matching [mode] beside
     * it: that contract carries profile, units and anything that changes a NUMBER, while a display choice
     * is device-local. Adding it would touch a byte-identical cross-platform contract for a preference
     * that means nothing on another device.
     */
    var gaugeNumerals by mutableStateOf(GaugeNumeralStyle.BOLD)
        private set

    fun load(ctx: Context) {
        mode = AppearanceMode.fromStorage(prefs(ctx).getString(KEY, AppearanceMode.SYSTEM.storageValue))
        gaugeNumerals = GaugeNumeralStyle.fromStorage(
            prefs(ctx).getString(GAUGE_KEY, GaugeNumeralStyle.BOLD.storageValue))
    }

    fun setGaugeNumerals(ctx: Context, value: GaugeNumeralStyle) {
        gaugeNumerals = value
        prefs(ctx).edit().putString(GAUGE_KEY, value.storageValue).apply()
    }

    fun set(ctx: Context, value: AppearanceMode) {
        mode = value
        prefs(ctx).edit().putString(KEY, value.storageValue).apply()
    }
}

/** The user's CHROME accent colour (buttons/links/selection/focus). Chrome only — the recovery/strain/
 *  sleep DATA colour worlds are never themed by this. Twin of macOS `AccentColor` (StrandDesign). */
enum class AccentColor(val storageValue: String, val label: String) {
    MINT("mint", "Mint"),
    WHOOP_BLUE("whoopBlue", "WHOOP Blue"),
    CUSTOM("custom", "Custom");

    companion object {
        /** Seeds the custom picker (mint) so a fresh Custom selection is not black. */
        const val DEFAULT_CUSTOM_HEX = "#176643"

        fun fromStorage(raw: String?): AccentColor =
            entries.firstOrNull { it.storageValue == raw } ?: MINT

        /** Parse `#RRGGBB` to a Color, falling back to [fallback] on any malformed value. */
        fun parseHex(hex: String, fallback: Color): Color {
            val rgb = hex.trim().removePrefix("#")
            if (rgb.length != 6 || rgb.any { it !in '0'..'9' && it !in 'a'..'f' && it !in 'A'..'F' }) {
                return fallback
            }
            return Color(("FF" + rgb).toLong(16))
        }

        /** Blend a hex toward white by [amount] (0..1) — the deterministic hover for a custom accent. */
        fun lighten(hex: String, amount: Float = 0.24f): Color {
            val c = parseHex(hex, Color(0xFF149A78))
            fun up(x: Float) = (x + (1 - x) * amount).coerceIn(0f, 1f)
            return Color(up(c.red), up(c.green), up(c.blue), 1f)
        }
    }
}

/** Chrome-accent preference, persisted in `noop_prefs` + snapshot state so the picker is live. [load] is
 *  called once from MainActivity; [setColor]/[setCustomHex] write + flip. Twin of the macOS
 *  `@AppStorage(AccentColor.storageKey/customHexKey)` app-root wiring. */
object AccentPrefs {
    private const val FILE = "noop_prefs"
    private const val KEY_COLOR = "accent.color"
    private const val KEY_CUSTOM = "accent.customHex"

    private fun prefs(ctx: Context): SharedPreferences =
        ctx.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    /** Live accent choice + custom hex read by the Palette accent getters; defaults until [load] runs. */
    var color by mutableStateOf(AccentColor.MINT)
        private set
    var customHex by mutableStateOf(AccentColor.DEFAULT_CUSTOM_HEX)
        private set

    fun load(ctx: Context) {
        color = AccentColor.fromStorage(prefs(ctx).getString(KEY_COLOR, AccentColor.MINT.storageValue))
        customHex = prefs(ctx).getString(KEY_CUSTOM, AccentColor.DEFAULT_CUSTOM_HEX)
            ?: AccentColor.DEFAULT_CUSTOM_HEX
    }

    fun setColor(ctx: Context, value: AccentColor) {
        color = value
        prefs(ctx).edit().putString(KEY_COLOR, value.storageValue).apply()
    }

    fun setCustomHex(ctx: Context, hex: String) {
        customHex = hex
        prefs(ctx).edit().putString(KEY_CUSTOM, hex).apply()
    }
}

/** A named THEME preset — a one-tap bundle coordinating accent + chart world + backdrop + card opacity.
 *  Pure orchestration over prefs that already exist; DERIVED (no stored value) via [matching], so tweaking
 *  any granular control resolves to [CUSTOM]. Theme MODE (light/dark) is independent. Twin of macOS
 *  `ThemePreset`. */
enum class ThemePreset(
    val storageValue: String,
    val label: String,
    val accent: AccentColor?,   // null for CUSTOM
    val chart: ChartStyle?,
    val backdrop: Boolean,
    val cardOpacity: Int,       // percent, 100 = solid
) {
    MINT("mint", "Mint", AccentColor.MINT, ChartStyle.TITANIUM, false, 100),
    OCEAN("ocean", "Ocean", AccentColor.WHOOP_BLUE, ChartStyle.TITANIUM, true, 100),
    CLASSIC("classic", "Classic", AccentColor.WHOOP_BLUE, ChartStyle.CLASSIC, true, 100),
    MIDNIGHT("midnight", "Midnight", AccentColor.MINT, ChartStyle.TITANIUM, false, 100),
    FROSTED("frosted", "Frosted", AccentColor.MINT, ChartStyle.TITANIUM, true, 85),
    CUSTOM("custom", "Custom", null, null, true, 100);

    companion object {
        /** The presets a user can pick (everything but the derived CUSTOM sentinel). */
        val selectable: List<ThemePreset> get() = entries.filter { it != CUSTOM }

        /** Which preset the live prefs correspond to, or CUSTOM when none match. */
        fun matching(accent: AccentColor, chart: ChartStyle, backdrop: Boolean, cardOpacity: Int): ThemePreset =
            selectable.firstOrNull {
                it.accent == accent && it.chart == chart && it.backdrop == backdrop && it.cardOpacity == cardOpacity
            } ?: CUSTOM
    }
}
