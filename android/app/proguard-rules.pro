# Flutter Wrapper
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Ignore unused Flutter Play Store Deferred Components classes (fixes R8 missing class error)
-dontwarn com.google.android.play.core.splitcompat.**
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**

# Agora RTC Engine
-keep class io.agora.** { *; }
-dontwarn io.agora.**

# Flutter CallKit Incoming & Local Notifications
-keep class com.hiennv.flutter_callkit_incoming.** { *; }
-keep class com.dexterous.flutterlocalnotifications.** { *; }

# Firebase, Crashlytics & Google Play Services
-keep class com.google.firebase.** { *; }
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod,SourceFile,LineNumberTable

# Gson (Required by flutter_local_notifications & flutter_callkit_incoming)
-keep class com.google.gson.** { *; }
-keep class * extends com.google.gson.TypeAdapter
-keep class * extends com.google.gson.InstanceCreator
-keep class * extends com.google.gson.JsonSerializer
-keep class * extends com.google.gson.JsonDeserializer
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken