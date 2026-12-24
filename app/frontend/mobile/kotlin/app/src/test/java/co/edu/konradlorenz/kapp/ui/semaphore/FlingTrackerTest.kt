package co.edu.konradlorenz.kapp.ui.semaphore

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class FlingTrackerTest {
    private fun one(x: Float, y: Float) = listOf(x to y)
    private val two = listOf(300f to 800f, 700f to 800f)

    @Test
    fun `a one finger drag leaves with its speed`() {
        val t = FlingTracker()
        (0..10).forEach { t.add(it * 16L, one(100f + it * 20f, 500f)) } // 20 px per 16 ms
        val v = t.finish(168)!!
        assertEquals(1250f, v.first, 60f)
        assertEquals(0f, v.second, 1f)
    }

    @Test
    fun `a flick of about 50 ms throws`() {
        val t = FlingTracker()
        listOf(0L, 16L, 32L, 48L).forEachIndexed { i, ms -> t.add(ms, one(100f, 900f - i * 60f)) }
        val v = t.finish(52)
        assertNotNull(v)
        assertEquals(-3750f, v!!.second, 100f)
    }

    @Test
    fun `dragging, stopping and letting go after a pause does not throw`() {
        val t = FlingTracker()
        (0..10).forEach { t.add(it * 16L, one(100f + it * 20f, 500f)) }
        // The finger rests: no events, and the lift comes 200 ms after the last move.
        assertNull(t.finish(160 + 200))
    }

    @Test
    fun `a pinch that lets go of both fingers does not throw the canvas`() {
        val t = FlingTracker()
        (0..8).forEach { t.add(it * 16L, two) }
        // One lifts: the centre would jump from 500 to 700 in one frame.
        t.add(144, one(700f, 800f))
        t.add(160, one(700f, 800f))
        assertNull(t.finish(170))
    }

    @Test
    fun `a pinch whose last finger then drags for a while does throw`() {
        val t = FlingTracker()
        (0..8).forEach { t.add(it * 16L, two) }
        (9..20).forEach { t.add(it * 16L, one(700f + (it - 9) * 20f, 800f)) }
        assertNotNull(t.finish(325))
    }

    @Test
    fun `lifting one finger before the other is not read as a fast move`() {
        val t = FlingTracker()
        (0..8).forEach { t.add(it * 16L, two) }
        // The finger left stays put, then lifts: the speed is zero, not the jump.
        (9..20).forEach { t.add(it * 16L, one(700f, 800f)) }
        val v = t.finish(325)
        assertNotNull(v)
        assertEquals(0f, v!!.first, 0.01f)
    }

    @Test
    fun `a drag that starts with one finger and ends with two does not throw`() {
        val t = FlingTracker()
        (0..6).forEach { t.add(it * 16L, one(100f + it * 30f, 500f)) }
        t.add(112, listOf(280f to 500f, 600f to 500f))
        assertNull(t.finish(120))
    }

    @Test
    fun `a touch that never moved has no speed, and the tracker starts clean again`() {
        val t = FlingTracker()
        t.add(0, one(10f, 10f))
        assertNull(t.finish(10))
        (0..10).forEach { t.add(1000L + it * 16L, one(0f, it * 10f)) }
        assertNotNull(t.finish(1165))
    }
}
