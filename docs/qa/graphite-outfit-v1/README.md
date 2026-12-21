# Graphite & Outfit V1

Design direction picked 21 Dec 2026 from Google Stitch project "NOOP Today Theme Variants".
Light: graphite canvas #F4F5F6, white cards, text #17191C / #434850, hairline #DFE2E6,
recovery green #176643, strain amber-brown #9E520A. Dark counterpart: ink #121519,
surface #1A1E24, mint #3CD49A, orange #F08C42. Type: Outfit (bundled, SIL OFL),
sentence-case labels, 16pt card radius, colour only where it means something.

Implemented at token level only: StrandPalette / StrandFont / NoopVisualStyle on Apple,
Palette / NoopType / Metrics on Android, plus Today label casing. No analytics, storage,
or stored-value changes. WHOOP 5.0 MG pending states are unchanged and remain honest.

Reference: today-reference.png (Stitch V1 Today). Native before/after screenshots still
needed from macOS/iOS and Android builds; this environment has no Swift or JDK toolchain.
