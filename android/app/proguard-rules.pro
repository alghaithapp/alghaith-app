# ZEGOCLOUD Express Engine — required for release builds.
-keep class **.zego.** { *; }
-dontwarn **.zego.**

# flutter_local_notifications (Gson): R8 يحذف التواقيع العامة فيرمي cancel()
# «Missing type parameter» من الاستدعاء الثاني. القواعد كما يوثّقها المكوّن.
-keepattributes Signature
-keepattributes *Annotation*
-dontwarn sun.misc.**
-keep class * extends com.google.gson.TypeAdapter
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer
-keepclassmembers,allowobfuscation class * {
  @com.google.gson.annotations.SerializedName <fields>;
}
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken
