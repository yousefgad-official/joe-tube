# yt-dlp (youtubedl-android) loads classes reflectively and ships its Python and
# ffmpeg payloads as zip files named *.so. Without these keeps R8 strips or
# renames what the library instantiates and the first call dies with
# "ExceptionInInitializerError: class d4 is not a concrete class" (seen on an
# emulator, logcat tag JOETUBE_YTDLP).
-dontobfuscate

-keep class com.yausername.** { *; }
-keep class org.apache.commons.compress.archivers.zip.** { *; }

-dontwarn com.yausername.**
-dontwarn org.apache.commons.**

# Jackson ships optional desktop-only adapters that reference java.beans and
# org.w3c.dom, which do not exist on Android. They are never used on a phone.
-dontwarn com.fasterxml.jackson.**
-dontwarn java.beans.**
-dontwarn org.w3c.dom.**

-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod
