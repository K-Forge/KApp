# Used by the preview build (R8, for a phone, #494). The release build does not minify yet.
#
# MSAL pulls in Nimbus JOSE, which can use Google Tink for Ed25519, X25519 and XChaCha20. KApp signs in
# with RSA/ECDSA only and does not ship Tink, so those classes are never loaded; R8 only complains that
# they are missing. These are the rules the Android Gradle plugin generated for exactly those.
-dontwarn com.google.crypto.tink.subtle.Ed25519Sign$KeyPair
-dontwarn com.google.crypto.tink.subtle.Ed25519Sign
-dontwarn com.google.crypto.tink.subtle.Ed25519Verify
-dontwarn com.google.crypto.tink.subtle.X25519
-dontwarn com.google.crypto.tink.subtle.XChaCha20Poly1305
