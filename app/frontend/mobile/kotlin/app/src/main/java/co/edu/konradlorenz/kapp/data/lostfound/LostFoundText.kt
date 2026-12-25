package co.edu.konradlorenz.kapp.data.lostfound

import java.time.LocalDate

/** The place as the map names it, most general first: "Edificio Central · Piso 2 · Cafetería". Never a code. */
fun Place.text(): String = listOfNotNull(buildingName, floorName, spaceName).joinToString(" · ")

private val MONTHS = listOf("ene.", "feb.", "mar.", "abr.", "may.", "jun.", "jul.", "ago.", "sep.", "oct.", "nov.", "dic.")

/**
 * The day it was found, short and in Spanish: "22 de dic.". The months are written here, not asked
 * of the platform, whose abbreviations differ between the JVM and Android. A date this build cannot
 * read is shown as it was sent.
 */
fun foundOnText(foundOn: String): String =
    runCatching { LocalDate.parse(foundOn).let { "${it.dayOfMonth} de ${MONTHS[it.monthValue - 1]}" } }
        .getOrDefault(foundOn)
