package co.edu.konradlorenz.kapp.data.profile

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** How reading a picked picture sorts out its failures (#296), without Android. */
class ReadPictureTest {

    private val notes = mutableListOf<String>()

    private fun read(decode: () -> android.graphics.Bitmap?) =
        readPicture(decode, describe = { it.javaClass.simpleName }, note = { notes += it })

    @Test
    fun `running out of memory is an unreadable picture, not a crash`() {
        val result = read { throw OutOfMemoryError() }

        assertEquals(PictureResult.Problem(PictureProblem.Unreadable), result)
        assertEquals(listOf("Picking a photo failed: OutOfMemoryError"), notes)
    }

    @Test
    fun `an exception is logged and is an unreadable picture`() {
        val result = read { throw java.io.IOException("x") }

        assertEquals(PictureResult.Problem(PictureProblem.Unreadable), result)
        assertEquals(listOf("Picking a photo failed: IOException"), notes)
    }

    @Test
    fun `a decoder that answers nothing leaves a line in the log`() {
        val result = read { null }

        assertEquals(PictureResult.Problem(PictureProblem.Unreadable), result)
        assertTrue(notes.single().contains("returned nothing"))
    }
}
