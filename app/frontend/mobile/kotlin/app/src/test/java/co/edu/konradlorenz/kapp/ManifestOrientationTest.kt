package co.edu.konradlorenz.kapp

import java.io.File
import java.util.Properties
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element

/** The app never turns: every Activity of ours in the merged manifest says portrait. */
class ManifestOrientationTest {
    private val android = "http://schemas.android.com/apk/res/android"

    @Test
    fun `every activity of ours is locked to portrait`() {
        val config = Properties().apply {
            checkNotNull(ManifestOrientationTest::class.java.classLoader.getResourceAsStream("com/android/tools/test_config.properties")) {
                "test_config.properties is missing: unitTests.isIncludeAndroidResources must be on"
            }.use(::load)
        }
        val manifest = File(config.getProperty("android_merged_manifest"))
        val document = DocumentBuilderFactory.newInstance().apply { isNamespaceAware = true }
            .newDocumentBuilder().parse(manifest)
        val root = document.documentElement
        val pkg = root.getAttribute("package").ifEmpty { "co.edu.konradlorenz.kapp" }
        val activities = document.getElementsByTagName("activity")
        val ours = (0 until activities.length).map { activities.item(it) as Element }.filter {
            val name = it.getAttributeNS(android, "name")
            name.startsWith(".") || name.startsWith("co.edu.konradlorenz.kapp")
        }
        assertTrue("no activity of ours in $manifest (package $pkg)", ours.isNotEmpty())
        val loose = ours.filter { it.getAttributeNS(android, "screenOrientation") != "portrait" }
            .map { it.getAttributeNS(android, "name") }
        assertTrue("Activities not locked to portrait: $loose", loose.isEmpty())
    }
}
