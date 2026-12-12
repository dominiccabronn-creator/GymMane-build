package com.gymmane.app

import android.content.Context
import android.speech.tts.TextToSpeech
import io.flutter.plugin.common.MethodChannel

/** Only fixed coaching phrases reach an installed offline voice. */
class AerobicVoice(private val context: Context) {
    private var engine: TextToSpeech? = null
    private var generation = 0
    private var pending: MethodChannel.Result? = null

    fun silence() { engine?.stop() }

    fun close() {
        generation++
        pending?.success(false)
        pending = null
        engine?.stop()
        engine?.shutdown()
        engine = null
    }

    fun prepare(language: String, result: MethodChannel.Result) {
        close()
        val token = generation
        pending = result
        engine = TextToSpeech(context.applicationContext) { status ->
            if (token != generation) return@TextToSpeech
            val ok = runCatching {
                val tts = engine ?: return@runCatching false
                if (status != TextToSpeech.SUCCESS) return@runCatching false
                val local = tts.voices?.firstOrNull {
                    it.locale.language == language && !it.isNetworkConnectionRequired &&
                        !it.features.orEmpty().contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED)
                } ?: return@runCatching false
                tts.setVoice(local) == TextToSpeech.SUCCESS
            }.getOrDefault(false)
            pending = null
            result.success(ok)
            if (!ok) close()
        }
    }

    fun say(text: String): Boolean {
        val tts = engine ?: return false
        if (tts.voice?.isNetworkConnectionRequired != false) return false
        return tts.speak(text.take(240), TextToSpeech.QUEUE_FLUSH, null, "aerobic") == TextToSpeech.SUCCESS
    }
}
