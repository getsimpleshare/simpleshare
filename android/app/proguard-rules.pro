# Preserve SimpleShare native Kotlin / MethodChannel entrypoints under R8
-keep class com.simpleshare.simpleshare.MainActivity { *; }
-keep class com.simpleshare.simpleshare.SafFileBridge { *; }
-keep class com.simpleshare.simpleshare.TransferForegroundService { *; }
