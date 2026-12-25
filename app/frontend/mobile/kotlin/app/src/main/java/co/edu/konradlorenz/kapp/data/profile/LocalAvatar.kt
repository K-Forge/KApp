package co.edu.konradlorenz.kapp.data.profile

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.ImageDecoder
import android.graphics.Paint
import android.graphics.Rect
import android.net.Uri
import android.os.Build
import android.util.Log
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import java.io.File
import kotlin.math.max

/**
 * The profile photo kept on this phone (issue #178). user.openapi.yaml takes a photo only as a URL
 * and has nowhere to upload one, so a photo picked here stays here until there is: in every build,
 * not only the demo, and the sheet that changes it says so.
 *
 * One pair of files per account, so whoever signs in next on the same phone does not inherit the
 * last person's face: the [photo] as cropped, and the [original] it was cropped from, so Ajustar
 * can start again from the whole picture.
 *
 * [changes] moves on every save and removal, so Inicio, which stays alive behind Perfil, shows the
 * new photo when it is next on screen.
 */
class LocalAvatar(private val folder: File) {

    constructor(context: Context) : this(File(context.filesDir, "avatars"))

    private val changed = MutableStateFlow(0)
    val changes: StateFlow<Int> = changed.asStateFlow()

    fun photo(userId: String): Bitmap? = read(file(userId, "photo"))

    fun original(userId: String): Bitmap? = read(file(userId, "original"))

    fun save(userId: String, photo: Bitmap, original: Bitmap) {
        folder.mkdirs()
        write(file(userId, "original"), original)
        write(file(userId, "photo"), photo)
        changed.update { it + 1 }
    }

    fun remove(userId: String) {
        file(userId, "photo").delete()
        file(userId, "original").delete()
        changed.update { it + 1 }
    }

    /** The id is the API's, a UUID or `visitor:<id>`: only its letters, digits and dashes are kept. */
    private fun file(userId: String, kind: String) =
        File(folder, "${userId.filter { it.isLetterOrDigit() || it == '-' }}-$kind.jpg")

    private fun read(file: File): Bitmap? = if (file.isFile) BitmapFactory.decodeFile(file.path) else null

    private fun write(file: File, bitmap: Bitmap) {
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 90, it) }
    }
}

/** Why a picked picture cannot be used: what the person is told, so they can pick another. */
enum class PictureProblem {
    /** The file is cut short or its data is broken. */
    Damaged,

    /** Too thin or too small to make a photo from. */
    TooSmall,

    /** Anything else: the phone could not read it. Trying again may work. */
    Unreadable,
}

/** What reading a picture the person picked came to. */
sealed interface PictureResult {
    class Picture(val bitmap: Bitmap) : PictureResult
    data class Problem(val problem: PictureProblem) : PictureResult
}

/** The shortest side, in pixels, of a picture worth cropping a photo from. */
const val MIN_PICTURE_SIDE = 64

/**
 * A picture the person picked, at most [maxSide] pixels on its longer side - plenty for a 512-pixel
 * photo, and small enough to keep in memory while it is adjusted. Software-backed, so it can be
 * drawn onto a Bitmap's canvas when cropped. When it cannot be used, which problem it has; the
 * exception is logged by type and reason, never with the picture's address.
 */
fun decodePicture(context: Context, uri: Uri, maxSide: Int = 1600): PictureResult = readPicture(
    decode = { decodeBitmap(context, uri, maxSide) },
    describe = { describeDecodeFailure(it, uri) },
    note = { Log.w(TAG, it) },
)

/**
 * [decode] a picture and sort out how it went. A huge picture can run the phone out of memory,
 * which is an Error, not an Exception: it is caught too, so Perfil says so instead of the app
 * closing. Every way it fails leaves a line in the log through [note].
 */
internal fun readPicture(
    decode: () -> Bitmap?,
    describe: (Throwable) -> String,
    note: (String) -> Unit,
): PictureResult = try {
    val bitmap = decode()
    when {
        bitmap == null -> {
            // Android before 9 decodes with BitmapFactory, which answers null instead of throwing.
            note("Picking a photo failed: the decoder returned nothing")
            PictureResult.Problem(PictureProblem.Unreadable)
        }
        minOf(bitmap.width, bitmap.height) < MIN_PICTURE_SIDE -> PictureResult.Problem(PictureProblem.TooSmall)
        else -> PictureResult.Picture(bitmap)
    }
} catch (e: Exception) {
    note("Picking a photo failed: ${describe(e)}")
    PictureResult.Problem(problemOf(e))
} catch (e: OutOfMemoryError) {
    note("Picking a photo failed: ${describe(e)}")
    PictureResult.Problem(PictureProblem.Unreadable)
}

/**
 * The size to decode a [width] x [height] picture at so its longer side is at most [maxSide], or
 * null when it already fits. Never under one pixel on a side: a very thin picture rounds to
 * nothing there, which the decoder refuses (#296).
 */
fun pictureTargetSize(width: Int, height: Int, maxSide: Int): Pair<Int, Int>? {
    val longest = max(width, height)
    if (longest <= maxSide) return null
    val ratio = maxSide.toFloat() / longest
    return (width * ratio).toInt().coerceAtLeast(1) to (height * ratio).toInt().coerceAtLeast(1)
}

private fun decodeBitmap(context: Context, uri: Uri, maxSide: Int): Bitmap? =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
        ImageDecoder.decodeBitmap(ImageDecoder.createSource(context.contentResolver, uri)) { decoder, info, _ ->
            pictureTargetSize(info.size.width, info.size.height, maxSide)?.let { (w, h) -> decoder.setTargetSize(w, h) }
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
        }
    } else {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        var sample = 1
        while (max(bounds.outWidth, bounds.outHeight) / (sample * 2) >= maxSide) sample *= 2
        context.contentResolver.openInputStream(uri)?.use {
            BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = sample })
        }
    }

/** A file cut short or with broken data is [PictureProblem.Damaged]; the rest, the phone could not read. */
private fun problemOf(e: Throwable): PictureProblem =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && e is ImageDecoder.DecodeException &&
        (e.error == ImageDecoder.DecodeException.SOURCE_INCOMPLETE || e.error == ImageDecoder.DecodeException.SOURCE_MALFORMED_DATA)
    ) PictureProblem.Damaged else PictureProblem.Unreadable

private const val TAG = "KAppAvatar"

/** The square [square] (left, top, side) of [original], as a [size]-pixel photo. */
fun cropPhoto(original: Bitmap, square: Triple<Int, Int, Int>, size: Int = 512): Bitmap {
    val (left, top, side) = square
    val photo = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
    Canvas(photo).drawBitmap(
        original,
        Rect(left, top, left + side, top + side),
        Rect(0, 0, size, size),
        Paint(Paint.FILTER_BITMAP_FLAG),
    )
    return photo
}

/**
 * What went wrong decoding a picture, fit for the log: the exception's type, its reason when the
 * decoder gives one and its message with the picture's address taken out. Never the address
 * itself, which names a file on the person's phone, nor any of the picture.
 */
fun describeDecodeFailure(e: Throwable, uri: Uri): String {
    val reason = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && e is ImageDecoder.DecodeException) " (error ${e.error})" else ""
    val path = uri.path?.takeIf { it.isNotEmpty() }
    val message = e.message?.replace(uri.toString(), "<uri>")?.let { if (path != null) it.replace(path, "<path>") else it }
    return "${e.javaClass.name}$reason${message?.let { ": $it" }.orEmpty()}"
}
