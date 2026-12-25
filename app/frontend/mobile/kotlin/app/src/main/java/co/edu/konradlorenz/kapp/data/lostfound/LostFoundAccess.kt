package co.edu.konradlorenz.kapp.data.lostfound

import co.edu.konradlorenz.kapp.data.session.ProfileRole

/**
 * Who sees lost and found: the three profile roles the contract admits. A visitor has no account,
 * and an account with no role sees the map and the profile only; both are refused with `403`, so
 * the app does not offer what it knows will be refused. A role this build does not know yet gets
 * the same answer: the safe one.
 */
fun canUseLostAndFound(role: ProfileRole?): Boolean =
    role == ProfileRole.Student || role == ProfileRole.Professor || role == ProfileRole.Staff
