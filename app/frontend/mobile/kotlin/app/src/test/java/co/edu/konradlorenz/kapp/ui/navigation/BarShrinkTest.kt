package co.edu.konradlorenz.kapp.ui.navigation

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BarShrinkTest {

    private fun bar(enabled: Boolean = true) = BarShrink(collapseAfter = 100f, expandAfter = 30f, enabled = enabled)

    @Test
    fun `a short scroll down leaves the bar open`() {
        val bar = bar()
        bar.scrolled(60f)
        assertFalse(bar.collapsed)
    }

    @Test
    fun `scrolling down far enough folds the bar`() {
        val bar = bar()
        repeat(5) { bar.scrolled(25f) }
        assertTrue(bar.collapsed)
    }

    @Test
    fun `a little scroll up opens it again`() {
        val bar = bar()
        bar.scrolled(150f)
        bar.scrolled(-31f)
        assertFalse(bar.collapsed)
    }

    @Test
    fun `a jitter that changes direction folds nothing`() {
        val bar = bar()
        repeat(20) {
            bar.scrolled(40f)
            bar.scrolled(-5f)
        }
        // The -5 never reaches 30, and the 40s are cut off each time by the change of direction.
        assertFalse(bar.collapsed)
    }

    @Test
    fun `the top of the content opens it`() {
        val bar = bar()
        bar.scrolled(150f)
        assertTrue(bar.collapsed)
        bar.scrolled(0f, atTop = true)
        assertFalse(bar.collapsed)
    }

    @Test
    fun `with touch exploration on it never folds`() {
        val bar = bar(enabled = false)
        bar.scrolled(1000f)
        assertFalse(bar.collapsed)
    }

    @Test
    fun `turning exploration on while folded opens it`() {
        val bar = bar()
        bar.scrolled(150f)
        bar.enabled = false
        bar.scrolled(10f)
        assertFalse(bar.collapsed)
    }

    @Test
    fun `a tap on the circle opens it and forgets the count`() {
        val bar = bar()
        bar.scrolled(150f)
        bar.open()
        bar.scrolled(60f)
        assertFalse(bar.collapsed)
    }
}
