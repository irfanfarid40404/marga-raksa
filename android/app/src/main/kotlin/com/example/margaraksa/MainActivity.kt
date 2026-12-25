package com.example.margaraksa

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageFormat
import android.graphics.Matrix
import android.graphics.Rect
import android.graphics.YuvImage
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.AudioManager
import android.media.ToneGenerator
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.content.ContextCompat
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarker
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val channelName = "margaraksa/face_landmarker"
    private val executor = Executors.newSingleThreadExecutor()
    @Volatile
    private var faceLandmarker: FaceLandmarker? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        initLandmarker()

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "detect" -> {
                        val nv21 = call.argument<ByteArray>("nv21")
                        val width = call.argument<Int>("width") ?: 0
                        val height = call.argument<Int>("height") ?: 0
                        val rotation = call.argument<Int>("rotation") ?: 0
                        if (nv21 == null || width <= 0 || height <= 0) {
                            result.success(mapOf("faceDetected" to false))
                            return@setMethodCallHandler
                        }
                        executor.execute {
                            val response = runDetection(nv21, width, height, rotation)
                            runOnUiThread { result.success(response) }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "margaraksa/camera_info")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "supportsConcurrentCameras" -> result.success(supportsConcurrentCameras())
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "margaraksa/system")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getFilesDir" -> result.success(filesDir.absolutePath)
                    "playAlertTone" -> {
                        val type = call.argument<String>("type") ?: "lane"
                        executor.execute { playTone(type) }
                        result.success(null)
                    }
                    "vibrate" -> {
                        val ms = (call.argument<Int>("durationMs") ?: 280).toLong()
                        triggerVibration(ms)
                        result.success(null)
                    }
                    "checkCameraPermission" -> {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.CAMERA
                        ) == PackageManager.PERMISSION_GRANTED
                        result.success(granted)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun playTone(type: String) {
        try {
            val tone = when (type) {
                "fatigue" -> ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD
                "vehicle" -> ToneGenerator.TONE_CDMA_HIGH_L
                else -> ToneGenerator.TONE_PROP_BEEP2
            }
            val durationMs = if (type == "fatigue") 450 else 280
            val tg = ToneGenerator(AudioManager.STREAM_ALARM, 95)
            tg.startTone(tone, durationMs)
            Thread.sleep((durationMs + 60).toLong())
            tg.release()
        } catch (_: Exception) {
        }
    }

    private fun triggerVibration(durationMs: Long) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                vm.defaultVibrator.vibrate(
                    VibrationEffect.createOneShot(durationMs, VibrationEffect.DEFAULT_AMPLITUDE)
                )
            } else {
                @Suppress("DEPRECATION")
                val v = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    v.vibrate(
                        VibrationEffect.createOneShot(durationMs, VibrationEffect.DEFAULT_AMPLITUDE)
                    )
                } else {
                    @Suppress("DEPRECATION")
                    v.vibrate(durationMs)
                }
            }
        } catch (_: Exception) {
        }
    }

    private fun supportsConcurrentCameras(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return false
        return try {
            val cm = getSystemService(Context.CAMERA_SERVICE) as CameraManager
            cm.concurrentCameraIds.any { group ->
                var hasBack = false
                var hasFront = false
                for (id in group) {
                    val facing = cm.getCameraCharacteristics(id)
                        .get(CameraCharacteristics.LENS_FACING)
                    if (facing == CameraCharacteristics.LENS_FACING_BACK) hasBack = true
                    if (facing == CameraCharacteristics.LENS_FACING_FRONT) hasFront = true
                }
                hasBack && hasFront
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun initLandmarker() {
        executor.execute {
            try {
                val baseOptions = BaseOptions.builder()
                    .setModelAssetPath("face_landmarker.task")
                    .build()
                val options = FaceLandmarker.FaceLandmarkerOptions.builder()
                    .setBaseOptions(baseOptions)
                    .setRunningMode(RunningMode.IMAGE)
                    .setNumFaces(1)
                    .setOutputFaceBlendshapes(true)
                    .build()
                faceLandmarker = FaceLandmarker.createFromOptions(this, options)
            } catch (_: Exception) {
                faceLandmarker = null
            }
        }
    }

    private fun runDetection(
        nv21: ByteArray,
        width: Int,
        height: Int,
        rotation: Int
    ): Map<String, Any> {
        val landmarker = faceLandmarker ?: return mapOf("faceDetected" to false)
        return try {
            val yuv = YuvImage(nv21, ImageFormat.NV21, width, height, null)
            val out = ByteArrayOutputStream()
            yuv.compressToJpeg(Rect(0, 0, width, height), 75, out)
            val jpegBytes = out.toByteArray()
            var bmp = BitmapFactory.decodeByteArray(jpegBytes, 0, jpegBytes.size)
                ?: return mapOf("faceDetected" to false)

            if (rotation != 0) {
                val matrix = Matrix().apply { postRotate(rotation.toFloat()) }
                val rotated = Bitmap.createBitmap(bmp, 0, 0, bmp.width, bmp.height, matrix, true)
                if (rotated != bmp) bmp.recycle()
                bmp = rotated
            }

            val mpImage = BitmapImageBuilder(bmp).build()
            val res = landmarker.detect(mpImage)
            bmp.recycle()

            val landmarksList = res.faceLandmarks()
            if (landmarksList.isEmpty()) {
                return mapOf("faceDetected" to false)
            }

            val lms = landmarksList[0]
            var minX = 1.0f
            var minY = 1.0f
            var maxX = 0.0f
            var maxY = 0.0f
            for (lm in lms) {
                if (lm.x() < minX) minX = lm.x()
                if (lm.y() < minY) minY = lm.y()
                if (lm.x() > maxX) maxX = lm.x()
                if (lm.y() > maxY) maxY = lm.y()
            }

            var eyeBlinkLeft = 0.0
            var eyeBlinkRight = 0.0
            var jawOpen = 0.0
            val blendshapesOpt = res.faceBlendshapes()
            if (blendshapesOpt.isPresent && blendshapesOpt.get().isNotEmpty()) {
                for (cat in blendshapesOpt.get()[0]) {
                    when (cat.categoryName()) {
                        "eyeBlinkLeft" -> eyeBlinkLeft = cat.score().toDouble()
                        "eyeBlinkRight" -> eyeBlinkRight = cat.score().toDouble()
                        "jawOpen" -> jawOpen = cat.score().toDouble()
                    }
                }
            }

            val leftEyeX = if (lms.size > 386) lms[386].x().toDouble() else 0.5
            val leftEyeY = if (lms.size > 386) lms[386].y().toDouble() else 0.4
            val rightEyeX = if (lms.size > 159) lms[159].x().toDouble() else 0.5
            val rightEyeY = if (lms.size > 159) lms[159].y().toDouble() else 0.4

            mapOf(
                "faceDetected" to true,
                "eyeBlinkLeft" to eyeBlinkLeft,
                "eyeBlinkRight" to eyeBlinkRight,
                "jawOpen" to jawOpen,
                "faceBox" to listOf(
                    minX.toDouble(),
                    minY.toDouble(),
                    maxX.toDouble(),
                    maxY.toDouble()
                ),
                "leftEye" to listOf(leftEyeX, leftEyeY),
                "rightEye" to listOf(rightEyeX, rightEyeY)
            )
        } catch (_: Exception) {
            mapOf("faceDetected" to false)
        }
    }

    override fun onDestroy() {
        faceLandmarker?.close()
        executor.shutdown()
        super.onDestroy()
    }
}
