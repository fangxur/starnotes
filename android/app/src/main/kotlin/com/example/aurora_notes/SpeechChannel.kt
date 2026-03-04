package com.example.aurora_notes

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/// Android MethodChannel 实现，对应 macOS 的 SpeechChannel.swift
///
/// Channel name: "aurora.notes/speech"
///
/// Dart → Android:
///   startListening    → null on success, FlutterError on failure
///   stopListening     → {"text": String, "audioPath": String}
///   requestPermission → Bool (通过 MainActivity 的权限回调处理)
///
/// Android → Dart callbacks:
///   onPartialResult   {"text": String}
///   onAvailabilityChanged {"available": Bool}
class SpeechChannel(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "aurora.notes/speech"
    }

    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private var recognizer: SpeechRecognizer? = null
    private var lastPartialText: String = ""
    private var pendingResult: MethodChannel.Result? = null
    private var stopResult: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "requestPermission" -> requestPermission(result)
            "startListening"    -> startListening(result)
            "stopListening"     -> stopListening(result)
            else                -> result.notImplemented()
        }
    }

    // ── requestPermission ────────────────────────────────────────────────────

    private fun requestPermission(result: MethodChannel.Result) {
        val granted = ContextCompat.checkSelfPermission(
            context, Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
        result.success(granted)
    }

    // ── startListening ───────────────────────────────────────────────────────

    private fun startListening(result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO)
            != PackageManager.PERMISSION_GRANTED
        ) {
            result.error("PERMISSION_DENIED", "麦克风权限未授予", null)
            return
        }

        if (!SpeechRecognizer.isRecognitionAvailable(context)) {
            result.error("NOT_AVAILABLE", "设备不支持语音识别", null)
            return
        }

        // 释放之前的实例
        teardown()
        lastPartialText = ""
        pendingResult = result

        recognizer = SpeechRecognizer.createSpeechRecognizer(context).apply {
            setRecognitionListener(object : RecognitionListener {
                override fun onReadyForSpeech(params: Bundle?) {}
                override fun onBeginningOfSpeech() {}
                override fun onRmsChanged(rmsdB: Float) {}
                override fun onBufferReceived(buffer: ByteArray?) {}
                override fun onEndOfSpeech() {}

                override fun onPartialResults(partialResults: Bundle?) {
                    val partial = partialResults
                        ?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                        ?.firstOrNull() ?: return
                    lastPartialText = partial
                    channel.invokeMethod("onPartialResult", mapOf("text" to partial))
                }

                override fun onResults(results: Bundle?) {
                    val text = results
                        ?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                        ?.firstOrNull() ?: ""
                    lastPartialText = text
                    channel.invokeMethod("onPartialResult", mapOf("text" to text))
                    // 识别自然结束时通知 Dart（如用户停止说话）
                    stopResult?.success(mapOf("text" to text, "audioPath" to ""))
                    stopResult = null
                }

                override fun onError(error: Int) {
                    val msg = speechErrorMessage(error)
                    // 如果 start 还未回调成功，先告知 start 失败
                    pendingResult?.error("STT_ERROR", msg, null)
                    pendingResult = null
                    // 如果正在等待 stop 结果，返回已有的 partial text
                    stopResult?.success(mapOf("text" to lastPartialText, "audioPath" to ""))
                    stopResult = null
                    channel.invokeMethod("onAvailabilityChanged", mapOf("available" to false))
                }

                override fun onEvent(eventType: Int, params: Bundle?) {}
            })

            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, "zh-CN")
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, "zh-CN")
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                // 不限制录音时长，等待 stopListening 主动停止
                putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 3000L)
                putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 3000L)
            }
            startListening(intent)
        }

        // startListening 成功，立即回调 Dart
        pendingResult?.success(null)
        pendingResult = null
    }

    // ── stopListening ────────────────────────────────────────────────────────

    private fun stopListening(result: MethodChannel.Result) {
        val r = recognizer
        if (r == null) {
            result.success(mapOf("text" to lastPartialText, "audioPath" to ""))
            return
        }
        stopResult = result
        r.stopListening()   // 触发 onResults 或 onError，在那里回调 result
    }

    // ── teardown ─────────────────────────────────────────────────────────────

    private fun teardown() {
        recognizer?.destroy()
        recognizer = null
        pendingResult = null
        stopResult = null
    }

    fun dispose() {
        teardown()
        channel.setMethodCallHandler(null)
    }

    // ── helpers ──────────────────────────────────────────────────────────────

    private fun speechErrorMessage(error: Int): String = when (error) {
        SpeechRecognizer.ERROR_AUDIO                -> "录音错误"
        SpeechRecognizer.ERROR_CLIENT               -> "客户端错误"
        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "权限不足"
        SpeechRecognizer.ERROR_NETWORK              -> "网络错误"
        SpeechRecognizer.ERROR_NETWORK_TIMEOUT      -> "网络超时"
        SpeechRecognizer.ERROR_NO_MATCH             -> "未能识别"
        SpeechRecognizer.ERROR_RECOGNIZER_BUSY      -> "识别器忙"
        SpeechRecognizer.ERROR_SERVER               -> "服务器错误"
        SpeechRecognizer.ERROR_SPEECH_TIMEOUT       -> "等待语音超时"
        else                                        -> "未知错误 ($error)"
    }
}
