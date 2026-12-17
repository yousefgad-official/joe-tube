# yt-dlp (youtubedl-android) loads classes reflectively and ships zip payloads
# as .so files. Without these keeps, R8 strips or renames what the library
# instantiates at runtime and the first call dies with
# "ExceptionInInitializerError: class d4 is not a concrete class".
-dontobfuscate

-keep class com.yausername.** { *; }
-keep class org.apache.commons.compress.archivers.zip.** { *; }
-keep class com.fasterxml.jackson.** { *; }

-dontwarn com.yausername.**
-dontwarn org.apache.commons.**

-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod
