package com.chengyu.app.media3

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class Media3TuningTest {
    @Test
    fun decoderPreferenceParsesKnownValuesAndFallsBackToAuto() {
        assertEquals(DecoderPreference.AUTO, DecoderPreference.from(null))
        assertEquals(DecoderPreference.AUTO, DecoderPreference.from("unknown"))
        assertEquals(DecoderPreference.HARDWARE, DecoderPreference.from("hardware"))
        assertEquals(DecoderPreference.SOFTWARE, DecoderPreference.from(" software "))
    }

    @Test
    fun filterValuesClampToRangeAndDetectIdentity() {
        val values = FilterValues.fromRaw(2.0, -2.0, 0.25)
        assertEquals(1f, values.brightness)
        assertEquals(-1f, values.contrast)
        assertEquals(0.25f, values.saturation)
        assertTrue(FilterValues.fromRaw(0.0, 0.0, 0.0).isIdentity)
    }

    @Test
    fun equalizerMapsBandsToNearestTargetFrequencyAndClampsGain() {
        assertEquals(0, EqualizerTuning.bandIndexForCenterHz(50))
        assertEquals(1, EqualizerTuning.bandIndexForCenterHz(250))
        assertEquals(2, EqualizerTuning.bandIndexForCenterHz(1000))
        assertEquals(3, EqualizerTuning.bandIndexForCenterHz(4000))
        assertEquals(4, EqualizerTuning.bandIndexForCenterHz(16000))

        assertEquals((-1500).toShort(), EqualizerTuning.bandLevelForGain(-2f, (-1500).toShort(), 1500))
        assertEquals(0.toShort(), EqualizerTuning.bandLevelForGain(0f, (-1500).toShort(), 1500))
        assertEquals(1500.toShort(), EqualizerTuning.bandLevelForGain(2f, (-1500).toShort(), 1500))

        val bands = EqualizerTuning.clampBandGains(listOf(2.0, -2.0, 0.5))
        assertEquals(listOf(1f, -1f, 0.5f, 0f, 0f), bands)
    }
}
