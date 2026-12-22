package dev.blasto.pulse_mobile

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

class CarVoiceBridgeHelper(private val activity: Activity, messenger: BinaryMessenger) {
    companion object {
        var current: CarVoiceBridgeHelper? = null
            private set
        var changed: (() -> Unit)? = null
    }

    private val channel = MethodChannel(messenger, "dev.blasto.pulse_mobile/car_voice")
    private val main = Handler(Looper.getMainLooper())
    private val audio = activity.getSystemService(Activity.AUDIO_SERVICE) as AudioManager
    private val attributes = AudioAttributes.Builder()
        .setUsage(if (Build.VERSION.SDK_INT >= 26) AudioAttributes.USAGE_ASSISTANT else AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build()
    private val focusListener = AudioManager.OnAudioFocusChangeListener {
        if (it < 0) cancel()
    }
    private var focus: AudioFocusRequest? = null
    private var recognizer: SpeechRecognizer? = null
    private var speech: TextToSpeech? = null
    private var pending: MethodChannel.Result? = null
    private val timeout = Runnable { cancel() }
    var template: Map<*, *>? = null
        private set

    init {
        current = this
        channel.setMethodCallHandler { call, result ->
            val language = if (call.argument<String>("language") == "es") "es-ES" else "en-US"
            when (call.method) {
                "updateTemplate" -> {
                    update(call.arguments)
                    result.success("Android Auto")
                }
                "stop" -> {
                    cancel()
                    update(null)
                    result.success(null)
                }
                "listen", "speak" -> {
                    cancel()
                    pending = result
                    main.postDelayed(timeout, 30000)
                    try {
                        if (!gainFocus()) cancel()
                        else if (call.method == "listen") listen(language, result)
                        else speak(language, call.argument<String>("text").orEmpty(), result)
                    } catch (_: RuntimeException) {
                        cancel()
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun update(data: Any?) {
        template = data as? Map<*, *>
        changed?.invoke()
    }

    private fun request(method: String, id: String, done: (Any?) -> Unit) {
        channel.invokeMethod(method, mapOf("source" to "androidAuto", "command" to id),
            object : MethodChannel.Result {
                override fun success(result: Any?) {
                    if (current === this@CarVoiceBridgeHelper) done(result)
                }
                override fun error(code: String, message: String?, details: Any?) = success(null)
                override fun notImplemented() = success(null)
            })
    }

    fun requestTemplate() = request("template", "", ::update)

    fun command(id: String, done: (String) -> Unit) =
        request("command", id) { done(it as? String ?: "") }

    @Suppress("DEPRECATION")
    private fun gainFocus(): Boolean {
        val transient = AudioManager.AUDIOFOCUS_GAIN_TRANSIENT
        val status = if (Build.VERSION.SDK_INT >= 26) {
            val request = AudioFocusRequest.Builder(transient).setAudioAttributes(attributes)
                .setOnAudioFocusChangeListener(focusListener).build()
            focus = request
            audio.requestAudioFocus(request)
        } else audio.requestAudioFocus(focusListener, AudioManager.STREAM_MUSIC, transient)
        return status == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
    }

    private fun listen(language: String, result: MethodChannel.Result) {
        if (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            if (activity.hasWindowFocus()) activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 741)
            cancel()
            return
        }
        val engine = SpeechRecognizer.createSpeechRecognizer(activity)
        recognizer = engine
        engine.setRecognitionListener(object : RecognitionListener {
            override fun onResults(results: Bundle?) {
                finish(result, results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull())
            }
            override fun onError(error: Int) = finish(result, null)
            override fun onReadyForSpeech(params: Bundle?) {}
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(rmsdB: Float) {}
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEndOfSpeech() {}
            override fun onPartialResults(partialResults: Bundle?) {}
            override fun onEvent(eventType: Int, params: Bundle?) {}
        })
        engine.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE, language))
    }

    private fun speak(language: String, text: String, result: MethodChannel.Result) {
        speech = TextToSpeech(activity) { status ->
            main.post {
                if (pending !== result) return@post
                val engine = speech ?: return@post
                if (status != TextToSpeech.SUCCESS || engine.setLanguage(Locale.forLanguageTag(language)) < 0) {
                    cancel()
                    return@post
                }
                engine.setAudioAttributes(attributes)
                engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(id: String?) {}
                    override fun onDone(id: String?) { main.post { finish(result, "ok") } }
                    @Deprecated("Required by UtteranceProgressListener")
                    override fun onError(id: String?) { main.post { finish(result, null) } }
                })
                if (engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, "pulse") == TextToSpeech.ERROR) cancel()
            }
        }
    }

    private fun cancel() { pending?.let { finish(it, null) } }

    @Suppress("DEPRECATION")
    private fun finish(result: MethodChannel.Result, value: String?) {
        if (pending !== result) return
        pending = null
        main.removeCallbacks(timeout)
        recognizer?.destroy()
        recognizer = null
        speech?.stop()
        speech?.shutdown()
        speech = null
        if (Build.VERSION.SDK_INT >= 26) focus?.let { audio.abandonAudioFocusRequest(it) }
        else audio.abandonAudioFocus(focusListener)
        focus = null
        result.success(value)
    }

    fun close() {
        cancel()
        channel.setMethodCallHandler(null)
        if (current === this) {
            current = null
            update(null)
        }
    }
}
