package com.ryanheise.just_audio;

/**
 * Decoupled public DSP facade exposed to the host app module so app-level
 * Kotlin code can configure native hardware BassBoost and Virtualizer
 * without depending directly on internal Media3 supertypes implemented by
 * {@link AudioPlayer}.
 */
public final class SineDspBridge {
    private SineDspBridge() {
    }

    public static void setNativeDspTuning(
        boolean bassEnabled,
        int bassStrength,
        boolean virtualizerEnabled,
        int virtualizerStrength
    ) {
        AudioPlayer.setSineDspTuning(
            bassEnabled,
            bassStrength,
            virtualizerEnabled,
            virtualizerStrength
        );
    }

    public static void setNativeDspTuning(
        boolean bassEnabled,
        int bassStrength,
        boolean virtualizerEnabled,
        int virtualizerStrength,
        boolean forceRebind
    ) {
        AudioPlayer.setSineDspTuning(
            bassEnabled,
            bassStrength,
            virtualizerEnabled,
            virtualizerStrength,
            forceRebind
        );
    }
}
