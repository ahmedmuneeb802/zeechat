package com.multilingual.lingualink

import android.content.Intent
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "zeechat/stt").setMethodCallHandler { call, result ->
            if (call.method == "transcribe") {
                transcribe(call.argument("path")!!, call.argument("locale")!!, result)
            } else if (call.method == "toWav") {
                val input = call.argument<String>("input")!!
                val output = call.argument<String>("output")!!
                worker.execute {
                    val ok = try { toWav(input, output) } catch (e: Exception) {
                        android.util.Log.w("ZeechatStt", "toWav failed", e); false
                    }
                    runOnUiThread { result.success(ok) }
                }
            } else {
                result.notImplemented()
            }
        }
    }

    private val worker = Executors.newSingleThreadExecutor()

    /** Decodes any audio file the phone can play to 16 kHz mono 16-bit WAV. */
    private fun toWav(input: String, output: String): Boolean {
        val ex = MediaExtractor()
        ex.setDataSource(input)
        var track = -1
        for (i in 0 until ex.trackCount) {
            if (ex.getTrackFormat(i).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true) { track = i; break }
        }
        if (track < 0) { ex.release(); return false }
        ex.selectTrack(track)
        val fmt = ex.getTrackFormat(track)
        val dec = MediaCodec.createDecoderByType(fmt.getString(MediaFormat.KEY_MIME)!!)
        dec.configure(fmt, null, null, 0)
        dec.start()
        var rate = fmt.getInteger(MediaFormat.KEY_SAMPLE_RATE)
        var ch = fmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
        val pcm = ByteArrayOutputStream()
        val info = MediaCodec.BufferInfo()
        var inDone = false
        var outDone = false
        var idle = 0
        while (!outDone && idle < 500) {
            if (!inDone) {
                val i = dec.dequeueInputBuffer(10000)
                if (i >= 0) {
                    val buf = dec.getInputBuffer(i)!!
                    val n = ex.readSampleData(buf, 0)
                    if (n < 0) {
                        dec.queueInputBuffer(i, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        inDone = true
                    } else {
                        dec.queueInputBuffer(i, 0, n, ex.sampleTime, 0)
                        ex.advance()
                    }
                }
            }
            val o = dec.dequeueOutputBuffer(info, 10000)
            if (o >= 0) {
                idle = 0
                val b = dec.getOutputBuffer(o)!!
                val arr = ByteArray(info.size)
                b.position(info.offset)
                b.get(arr)
                pcm.write(arr)
                dec.releaseOutputBuffer(o, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) outDone = true
            } else if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                rate = dec.outputFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                ch = dec.outputFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            } else {
                idle++
            }
        }
        dec.stop(); dec.release(); ex.release()
        val src = ByteBuffer.wrap(pcm.toByteArray()).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
        val frames = src.remaining() / ch
        if (frames == 0) return false
        val outN = (frames.toLong() * 16000 / rate).toInt()
        val out = ByteBuffer.allocate(44 + outN * 2).order(ByteOrder.LITTLE_ENDIAN)
        out.put("RIFF".toByteArray()).putInt(36 + outN * 2).put("WAVEfmt ".toByteArray())
        out.putInt(16).putShort(1).putShort(1).putInt(16000).putInt(32000).putShort(2).putShort(16)
        out.put("data".toByteArray()).putInt(outN * 2)
        for (k in 0 until outN) {
            val f = minOf((k.toLong() * rate / 16000).toInt(), frames - 1)
            var s = 0
            for (c in 0 until ch) s += src.get(f * ch + c)
            out.putShort((s / ch).toShort())
        }
        File(output).writeBytes(out.array())
        return true
    }

    /** Runs the phone's speech recogniser on a recorded 16 kHz mono WAV (Android 13+). */
    private fun transcribe(path: String, locale: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33 || !SpeechRecognizer.isRecognitionAvailable(this)) {
            result.success(null)
            return
        }
        val pcm = File.createTempFile("stt", ".pcm", cacheDir)
        val bytes = File(path).readBytes()
        pcm.writeBytes(if (bytes.size > 44) bytes.copyOfRange(44, bytes.size) else bytes)
        val fd = ParcelFileDescriptor.open(pcm, ParcelFileDescriptor.MODE_READ_ONLY)
        val rec = SpeechRecognizer.createSpeechRecognizer(this)
        val text = StringBuilder()
        val main = Handler(Looper.getMainLooper())
        var done = false
        fun finish() {
            if (done) return
            done = true
            main.removeCallbacksAndMessages(null)
            rec.destroy()
            fd.close()
            pcm.delete()
            result.success(text.toString().trim().ifEmpty { null })
        }
        fun add(b: Bundle?) {
            b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.let { text.append(it).append(' ') }
        }
        rec.setRecognitionListener(object : RecognitionListener {
            override fun onResults(b: Bundle?) { add(b); finish() }
            override fun onSegmentResults(b: Bundle) { add(b) }
            override fun onEndOfSegmentedSession() { finish() }
            override fun onError(error: Int) {
                android.util.Log.w("ZeechatStt", "recogniser error $error")
                finish()
            }
            override fun onReadyForSpeech(b: Bundle?) {}
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(v: Float) {}
            override fun onBufferReceived(b: ByteArray?) {}
            override fun onEndOfSpeech() {}
            override fun onPartialResults(b: Bundle?) {}
            override fun onEvent(t: Int, b: Bundle?) {}
        })
        rec.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, locale)
            putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, fd)
            putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, 1)
            putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
            putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, 16000)
            putExtra(RecognizerIntent.EXTRA_SEGMENTED_SESSION, RecognizerIntent.EXTRA_AUDIO_SOURCE)
        })
        main.postDelayed({ finish() }, 60000)
    }
}
