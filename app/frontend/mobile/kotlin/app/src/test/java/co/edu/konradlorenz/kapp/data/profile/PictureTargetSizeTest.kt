package co.edu.konradlorenz.kapp.data.profile

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The size a picked picture is decoded at (#296). */
class PictureTargetSizeTest {

    @Test
    fun `a picture that fits is decoded as it is`() {
        assertNull(pictureTargetSize(1200, 900, 1600))
    }

    @Test
    fun `a large picture keeps its proportions`() {
        assertEquals(1600 to 900, pictureTargetSize(3200, 1800, 1600))
    }

    @Test
    fun `a very thin picture never rounds to nothing on its short side`() {
        // 3000 x 1 scaled to 1600 wide is 0.53 high: the decoder refuses a side of 0.
        assertEquals(1600 to 1, pictureTargetSize(3000, 1, 1600))
        assertEquals(1 to 1600, pictureTargetSize(1, 3000, 1600))
    }
}
