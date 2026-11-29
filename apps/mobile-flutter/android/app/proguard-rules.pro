# R8 rules for the release build (isMinifyEnabled). Flutter, Room, WorkManager
# and the AndroidX libraries ship their own consumer rules; these cover what
# they do not.

# security-crypto (EncryptedSharedPreferences) uses Tink, which reaches its
# protobuf key classes by reflection.
-keep class com.google.crypto.tink.** { *; }
-keep class androidx.security.crypto.** { *; }
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**
-dontwarn org.checkerframework.**
# Tink's optional key downloader (never used here) references these.
-dontwarn com.google.api.client.**
-dontwarn org.joda.time.**

# Stack traces in bug reports stay readable.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
