// Regras do libGDX para o R8 (release). Mantidas mínimas e explícitas.
-keep class com.badlogic.gdx.** { *; }
-keep class com.sinaleterno.game.android.AndroidLauncher { *; }
-keepclassmembers class * implements com.badlogic.gdx.utils.Json$Serializable { *; }
-dontwarn org.lwjgl.**
-dontwarn org.jetbrains.annotations.**
