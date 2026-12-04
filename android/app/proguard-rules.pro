-dontwarn com.google.errorprone.annotations.CanIgnoreReturnValue
-dontwarn com.google.errorprone.annotations.CheckReturnValue
-dontwarn com.google.errorprone.annotations.Immutable
-dontwarn com.google.errorprone.annotations.RestrictedApi
-dontwarn javax.annotation.Nullable
-dontwarn javax.annotation.concurrent.GuardedBy
# Garmin Connect IQ SDK: Garmin Connect schickt Parcelables (IQDevice, IQApp ...) per Klassenname.
# Werden die Klassen von R8 umbenannt, stürzt die App beim Empfang ab (ClassNotFoundException).
-keep class com.garmin.android.connectiq.** { *; }
-keep class com.garmin.** { *; }
-keepclassmembers class * implements android.os.Parcelable {
    public static final ** CREATOR;
}
-dontwarn com.garmin.**

# Flutter (wie die Standardregeln des Flutter-Gradle-Plugins, falls sie durch eigene proguardFiles ersetzt werden)
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**
-dontwarn com.google.android.play.core.**
