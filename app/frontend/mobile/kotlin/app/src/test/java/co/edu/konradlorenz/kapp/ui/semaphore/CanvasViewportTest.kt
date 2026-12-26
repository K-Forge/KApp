package co.edu.konradlorenz.kapp.ui.semaphore

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CanvasViewportTest {
    // A phone: 1080 x 2000 px at 3x, over a canvas of 9 columns, 3.6 columns' worth of rows.
    private val frame = CanvasViewport.Frame(
        viewWidth = 1080f, viewHeight = 2000f, contentWidth = 1764f, contentHeight = 1000f,
        density = 3f, topInset = 300f, bottomInset = 300f,
    )

    @Test
    fun `Todo shows the whole canvas, centred, under the headings`() {
        val v = CanvasViewport.fitAll(frame)
        val right = v.screenX(frame, frame.contentWidth)
        assertTrue(v.screenX(frame, 0f) >= 0f && right <= frame.viewWidth)
        assertEquals(frame.topInset, v.offsetY, 0.5f)
        assertEquals(v.screenX(frame, 0f), frame.viewWidth - right, 1f)
    }

    @Test
    fun `it opens on a column at a readable size, centred on it`() {
        val v = CanvasViewport.opening(frame, columnLeft = 5 * 196f + 20f, columnWidth = 148f)
        assertEquals(CanvasViewport.READABLE_ZOOM, v.zoom, 0.001f)
        assertEquals(frame.viewWidth / 2f, v.screenX(frame, 5 * 196f + 20f + 74f), 1f)
    }

    @Test
    fun `a pinch keeps the point under the fingers where it is`() {
        val v = CanvasViewport(zoom = 0.9f, offsetX = -400f, offsetY = 300f)
        val under = v.contentX(frame, 540f) to v.contentY(frame, 900f)
        val z = v.zoomed(frame, 1.5f, 540f, 900f)
        assertEquals(under.first, z.contentX(frame, 540f), 0.05f)
        assertEquals(under.second, z.contentY(frame, 900f), 0.05f)
    }

    @Test
    fun `zoom never goes past the bounds`() {
        val v = CanvasViewport.fitAll(frame)
        assertEquals(frame.maxZoom, v.zoomed(frame, 100f, 500f, 800f).zoom, 0.0001f)
        assertEquals(frame.minZoom, v.zoomed(frame, 0.001f, 500f, 800f).zoom, 0.0001f)
    }

    @Test
    fun `the canvas can not be dragged out of sight`() {
        val v = CanvasViewport(0.9f, 0f, 300f).panned(frame, 100000f, 100000f)
        assertEquals(frame.viewWidth * CanvasViewport.EDGE_SLACK, v.offsetX, 0.01f)
        val far = CanvasViewport(0.9f, 0f, 300f).panned(frame, -100000f, -100000f)
        assertEquals(frame.viewWidth * 0.75f - frame.contentWidth * 3f * 0.9f, far.offsetX, 0.01f)
        assertTrue(far.screenY(frame, frame.contentHeight) >= frame.viewHeight * 0.75f - 0.01f)
    }

    @Test
    fun `a double tap goes in, and back to Todo once it is as close as it goes`() {
        val v = CanvasViewport.fitAll(frame)
        assertTrue(v.doubleTapped(frame, 500f, 900f).zoom > v.zoom)
        val closest = CanvasViewport(frame.maxZoom, -500f, 300f)
        assertEquals(CanvasViewport.fitAll(frame), closest.doubleTapped(frame, 500f, 900f))
    }

    @Test
    fun `far out, a box is only its colour`() {
        assertTrue(CanvasViewport(0.3f, 0f, 0f).isFar())
        assertTrue(!CanvasViewport(0.9f, 0f, 0f).isFar())
    }

    private val boxes = listOf(
        CanvasBox("a", 20f, 20f, 148f, 58f),
        CanvasBox("b", 20f, 100f, 148f, 58f),
        CanvasBox("c", 216f, 20f, 148f, 58f),
    )

    @Test
    fun `a tap on a box selects it`() {
        val v = CanvasViewport(1f, 0f, 0f)
        assertEquals("a", v.boxAt(frame, boxes, 90f * 3, 49f * 3, minTouch = 144f)?.code)
    }

    @Test
    fun `far out, a tap near a tiny box still selects the nearest one`() {
        val v = CanvasViewport(0.2f, 0f, 0f)
        // Box "a" is 30 x 10 px on screen at 0.2; a tap a little below its centre is within 48 dp.
        val centre = boxes[0]
        val x = v.screenX(frame, centre.centreX)
        val y = v.screenY(frame, centre.centreY)
        assertEquals("a", v.boxAt(frame, boxes, x, y + 10f, minTouch = 144f)?.code)
        // Between a and b, the nearer centre wins.
        assertEquals("b", v.boxAt(frame, boxes, x, v.screenY(frame, 100f + 20f), minTouch = 144f)?.code)
    }

    @Test
    fun `a course under the card is brought into the free area, and one in plain sight is left`() {
        val low = CanvasBox("low", 20f, 600f, 148f, 58f)
        val v = CanvasViewport(0.9f, 0f, 300f)
        assertTrue(v.screenY(frame, low.centreY) > frame.viewHeight - 700f)
        val r = v.revealed(frame, low, bottomReserve = 700f)
        assertEquals((frame.topInset + frame.viewHeight - 700f) / 2f, r.screenY(frame, low.centreY), 1f)
        val seen = CanvasBox("seen", 20f, 50f, 148f, 58f)
        assertEquals(v, v.revealed(frame, seen, bottomReserve = 700f))
    }

    @Test
    fun `turning the phone keeps the point at the centre where it was`() {
        val v = CanvasViewport(1.2f, -900f, 150f)
        val kept = v.memory(frame)
        val turned = frame.copy(viewWidth = 2000f, viewHeight = 1080f, topInset = 200f, bottomInset = 200f)
        val back = CanvasViewport.restore(turned, kept)
        assertEquals(kept.zoom, back.zoom, 0.0001f)
        assertEquals(kept.centreX, back.contentX(turned, 1000f), 0.5f)
        assertEquals(kept.centreY, back.contentY(turned, 540f), 0.5f)
    }

    @Test
    fun `a tap on empty canvas selects nothing`() {
        val v = CanvasViewport(1f, 0f, 0f)
        assertNull(v.boxAt(frame, boxes, 700f * 3, 600f * 3, minTouch = 144f))
    }

    // A short view: 1520 px high, where a quarter (380) is less than what the controls take.
    private fun short(bottomInset: Float) = CanvasViewport.Frame(
        viewWidth = 720f, viewHeight = 1520f, contentWidth = 1764f, contentHeight = 1000f,
        density = 2.25f, topInset = 300f, bottomInset = bottomInset,
    )

    @Test
    fun `on a short view the last row can be moved clear of the controls`() {
        for (inset in listOf(520f, 760f)) { // controls alone, and with the palette of Planear
            val f = short(inset)
            val v = CanvasViewport(1f, 0f, -100000f).clamped(f)
            val bottom = v.screenY(f, f.contentHeight)
            assertTrue("inset $inset: bottom $bottom", bottom <= f.viewHeight - inset + 0.5f)
        }
    }

    @Test
    fun `on a short view the first row can sit under the headings`() {
        val f = short(520f).copy(topInset = 500f) // headings taller than a quarter of the view
        val v = CanvasViewport(1f, 0f, 100000f).clamped(f)
        assertEquals(f.topInset, v.offsetY, 0.5f)
    }
}
