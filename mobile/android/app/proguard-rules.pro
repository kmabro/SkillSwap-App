# SkillSwap release shrinking rules.
#
# Flutter engine and Firebase plugins ship their own consumer R8 rules, so
# only extras needed by this app's dependency set live here.

# Keep crash-report stack traces useful: retain source file + line numbers.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile

# google_sign_in / play services auth use reflection across the
# com.google.android.gms boundary.
-keep class com.google.android.gms.** { *; }

# file_picker + image_picker hand intents to Android system activities; their
# result parselables must survive R8.
-keep class android.os.Parcelable$Creator { *; }
