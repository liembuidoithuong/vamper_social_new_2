package com.example.vamper

import android.app.Activity
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionConfig
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.cloudwebrtc.webrtc.MethodCallHandlerImpl
import com.cloudwebrtc.webrtc.audio.LocalAudioTrack
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import org.webrtc.AudioSource
import org.webrtc.AudioTrack
import org.webrtc.MediaConstraints
import org.webrtc.MediaStream
import org.webrtc.PeerConnectionFactory
import org.webrtc.audio.JavaAudioDeviceModule
import java.util.UUID

class SystemAudioCapturePlugin :
    FlutterPlugin,
    ActivityAware,
    MethodChannel.MethodCallHandler,
    PluginRegistry.ActivityResultListener {
    private val channelName = "vamper/system_audio"
    private var activityBinding: ActivityPluginBinding? = null
    private val currentActivity: Activity
        get() = activityBinding?.activity
            ?: throw IllegalStateException(
                "The system audio plugin is not attached to an Activity.",
            )
    private var audioRecord: AudioRecord? = null
    private var mediaProjection: MediaProjection? = null
    private var audioDeviceModule: JavaAudioDeviceModule? = null
    private var peerConnectionFactory: PeerConnectionFactory? = null
    private var audioSource: AudioSource? = null
    private var audioTrack: AudioTrack? = null
    private var streamId: String? = null
    private var trackId: String? = null
    private var capturePermissionResult: MethodChannel.Result? = null
    private val capturePermissionRequestCode = 94731

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        attach(binding.binaryMessenger)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding?.removeActivityResultListener(this)
        activityBinding = null
    }

    override fun onReattachedToActivityForConfigChanges(
        binding: ActivityPluginBinding,
    ) {
        activityBinding = binding
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivity() {
        activityBinding?.removeActivityResultListener(this)
        activityBinding = null
    }

    private var channel: MethodChannel? = null

    private fun attach(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, channelName)
        channel?.setMethodCallHandler(this)
    }

    override fun onActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: android.content.Intent?,
    ): Boolean {
        if (requestCode != capturePermissionRequestCode) return false
        handleCapturePermissionResult(resultCode, data)
        return true
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> start(result)
            "stop" -> stop(result)
            "requestCapturePermission" -> requestCapturePermission(call, result)
            "startForeground" -> startForeground(result)
            "stopForeground" -> stopForeground(result)
            else -> result.notImplemented()
        }

    }

    private fun handleCapturePermissionResult(
        resultCode: Int,
        data: android.content.Intent?,
    ) {
        val pendingResult = capturePermissionResult
        capturePermissionResult = null
        if (pendingResult == null) return
        if (resultCode != Activity.RESULT_OK || data == null) {
            pendingResult.success(false)
            return
        }
        try {
            val plugin = FlutterWebRTCPlugin.sharedSingleton
                ?: throw IllegalStateException(
                    "Flutter WebRTC is not attached.",
                )
            val handler = getPrivateField(plugin, "methodCallHandler")
            val getUserMediaImpl = getPrivateField(handler, "getUserMediaImpl")
            setPrivateField(
                getUserMediaImpl,
                "mediaProjectionData",
                data,
            )
            pendingResult.success(true)
        } catch (error: Throwable) {
            pendingResult.error(
                "capture_permission_failed",
                error.message ?: "Unable to save screen capture permission.",
                null,
            )
        }
    }

    private fun requestCapturePermission(
        call: MethodCall,
        result: MethodChannel.Result,
    ) {
        if (capturePermissionResult != null) {
            result.error(
                "capture_permission_in_progress",
                "A screen capture permission request is already active.",
                null,
            )
            return
        }
        val fullScreenOnly = call.argument<Boolean>("fullScreenOnly") == true
        val projectionManager =
            currentActivity.getSystemService(MediaProjectionManager::class.java)
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val config = if (fullScreenOnly) {
                MediaProjectionConfig.createConfigForDefaultDisplay()
            } else {
                MediaProjectionConfig.createConfigForUserChoice()
            }
            projectionManager.createScreenCaptureIntent(config)
        } else {
            projectionManager.createScreenCaptureIntent()
        }
        capturePermissionResult = result
        currentActivity.startActivityForResult(
            intent,
            capturePermissionRequestCode,
        )
    }

    private fun start(result: MethodChannel.Result) {
        try {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                throw IllegalStateException(
                    "System audio sharing requires Android 10 or newer.",
                )
            }
            if (streamId != null && trackId != null) {
                result.success(
                    mapOf(
                        "stream_id" to streamId,
                        "track_id" to trackId,
                    ),
                )
                return
            }

            val permissionIntent = getMediaProjectionPermissionIntent()
            val projectionManager =
                currentActivity.getSystemService(MediaProjectionManager::class.java)
            val projection = projectionManager.getMediaProjection(
                Activity.RESULT_OK,
                permissionIntent,
            ) ?: throw IllegalStateException(
                "The MediaProjection permission was not available.",
            )
            mediaProjection = projection

            val audioFormat = AudioFormat.Builder()
                .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                .setSampleRate(48000)
                .setChannelMask(AudioFormat.CHANNEL_IN_STEREO)
                .build()
            val playbackConfig =
                AudioPlaybackCaptureConfiguration.Builder(projection)
                    .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
                    .addMatchingUsage(AudioAttributes.USAGE_GAME)
                    .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
                    .build()
            val minBufferSize = AudioRecord.getMinBufferSize(
                48000,
                AudioFormat.CHANNEL_IN_STEREO,
                AudioFormat.ENCODING_PCM_16BIT,
            )
            if (minBufferSize <= 0) {
                throw IllegalStateException(
                    "The device does not support system audio capture.",
                )
            }
            val record = AudioRecord.Builder()
                .setAudioFormat(audioFormat)
                .setBufferSizeInBytes(minBufferSize * 2)
                .setAudioPlaybackCaptureConfig(playbackConfig)
                .build()
            audioRecord = record

            val adm = JavaAudioDeviceModule.builder(
                currentActivity.applicationContext,
            )
                .setAudioSource(MediaRecorder.AudioSource.REMOTE_SUBMIX)
                .setAudioFormat(AudioFormat.ENCODING_PCM_16BIT)
                .setInputSampleRate(48000)
                .setUseStereoInput(true)
                .setUseHardwareAcousticEchoCanceler(false)
                .setUseHardwareNoiseSuppressor(false)
                .setUseLowLatency(false)
                .createAudioDeviceModule()
            audioDeviceModule = adm

            val webRtcAudioRecord = getPrivateField(adm, "audioInput")
            setPrivateField(
                webRtcAudioRecord,
                "audioRecord",
                record,
            )
            invokePublicMethod(webRtcAudioRecord, "initRecordingIfNeeded")

            val factory = PeerConnectionFactory.builder()
                .setAudioDeviceModule(adm)
                .createPeerConnectionFactory()
            peerConnectionFactory = factory

            val source = factory.createAudioSource(MediaConstraints())
            audioSource = source
            val currentTrackId = "vamper-system-audio-${UUID.randomUUID()}"
            val currentStreamId = "vamper-system-audio-stream-${UUID.randomUUID()}"
            val track = factory.createAudioTrack(currentTrackId, source)
            val stream = factory.createLocalMediaStream(currentStreamId)
            stream.addTrack(track)

            val handler = getFlutterWebRtcHandler()
            handler.putLocalTrack(
                currentTrackId,
                LocalAudioTrack(track),
            )
            handler.putLocalStream(currentStreamId, stream)

            if (!adm.requestStartRecording()) {
                throw IllegalStateException(
                    "Unable to start system audio recording.",
                )
            }

            trackId = currentTrackId
            streamId = currentStreamId
            audioTrack = track
            result.success(
                mapOf(
                    "stream_id" to currentStreamId,
                    "track_id" to currentTrackId,
                ),
            )
        } catch (error: Throwable) {
            stopNativeCapture()
            result.error(
                "system_audio_start_failed",
                error.message ?: "Unable to start system audio capture.",
                null,
            )
        }
    }

    private fun stop(result: MethodChannel.Result) {
        try {
            stopNativeCapture()
            result.success(null)
        } catch (error: Throwable) {
            result.error(
                "system_audio_stop_failed",
                error.message ?: "Unable to stop system audio capture.",
                null,
            )
        }
    }

    private fun startForeground(result: MethodChannel.Result) {
        var completed = false
        ScreenShareForegroundService.start(currentActivity) {
            if (!completed) {
                completed = true
                result.success(null)
            }
        }
        Handler(Looper.getMainLooper()).postDelayed({
            if (!completed) {
                completed = true
                result.error(
                    "foreground_start_timeout",
                    "The screen-share foreground service did not start.",
                    null,
                )
            }
        }, 2_000)
    }

    private fun stopForeground(result: MethodChannel.Result) {
        ScreenShareForegroundService.stop(currentActivity)
        result.success(null)
    }

    private fun stopNativeCapture() {
        val handler = try {
            getFlutterWebRtcHandler()
        } catch (_: Throwable) {
            null
        }
        try {
            streamId?.let { id ->
                handler?.streamDispose(id)
            }
        } catch (error: Throwable) {
            Log.e(channelName, "Unable to dispose system audio stream", error)
        }
        try {
            audioDeviceModule?.requestStopRecording()
        } catch (error: Throwable) {
            Log.e(channelName, "Unable to stop system audio recording", error)
        }
        try {
            audioDeviceModule?.release()
        } catch (error: Throwable) {
            Log.e(channelName, "Unable to release system audio module", error)
        }
        try {
            audioTrack?.dispose()
        } catch (error: Throwable) {
            Log.e(channelName, "Unable to dispose system audio track", error)
        }
        try {
            audioSource?.dispose()
        } catch (error: Throwable) {
            Log.e(channelName, "Unable to dispose system audio source", error)
        }
        try {
            peerConnectionFactory?.dispose()
        } catch (error: Throwable) {
            Log.e(channelName, "Unable to dispose system audio factory", error)
        }
        try {
            if (audioRecord?.recordingState == AudioRecord.RECORDSTATE_RECORDING) {
                audioRecord?.stop()
            }
        } catch (error: Throwable) {
            Log.e(channelName, "Unable to stop system audio record", error)
        }
        try {
            audioRecord?.release()
        } catch (error: Throwable) {
            Log.e(channelName, "Unable to release system audio record", error)
        }
        try {
            mediaProjection?.stop()
        } catch (error: Throwable) {
            Log.e(channelName, "Unable to stop MediaProjection", error)
        }

        audioRecord = null
        mediaProjection = null
        audioDeviceModule = null
        peerConnectionFactory = null
        audioSource = null
        audioTrack = null
        streamId = null
        trackId = null
    }

    private fun getMediaProjectionPermissionIntent(): android.content.Intent {
        val plugin = FlutterWebRTCPlugin.sharedSingleton
            ?: throw IllegalStateException(
                "Flutter WebRTC is not attached.",
            )
        val handler = getPrivateField(plugin, "methodCallHandler")
        val getUserMediaImpl = getPrivateField(handler, "getUserMediaImpl")
        val intent = getPrivateField(getUserMediaImpl, "mediaProjectionData")
        return intent as? android.content.Intent
            ?: throw IllegalStateException(
                "Screen capture permission was not granted.",
            )
    }

    private fun getFlutterWebRtcHandler(): MethodCallHandlerImpl {
        val plugin = FlutterWebRTCPlugin.sharedSingleton
            ?: throw IllegalStateException(
                "Flutter WebRTC is not attached.",
            )
        return getPrivateField(plugin, "methodCallHandler")
            as MethodCallHandlerImpl
    }

    private fun getPrivateField(instance: Any, name: String): Any {
        val field = instance.javaClass.getDeclaredField(name)
        field.isAccessible = true
        return field.get(instance)
            ?: throw IllegalStateException(
                "Unable to read $name.",
            )
    }

    private fun setPrivateField(instance: Any, name: String, value: Any) {
        val field = instance.javaClass.getDeclaredField(name)
        field.isAccessible = true
        field.set(instance, value)
    }

    private fun invokePublicMethod(instance: Any, name: String) {
        val method = instance.javaClass.getMethod(name)
        method.invoke(instance)
    }
}
