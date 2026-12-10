# Room은 생성된 *_Impl 클래스를 리플렉션으로 만든다 → R8이 지우면 시작하자마자 죽는다
# (WorkManager의 WorkDatabase_Impl: "Failed to create an instance of androidx.work.impl.WorkDatabase")
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class * extends androidx.work.InputMerger { <init>(); }

# ONNX Runtime (YOLOv10s) R8 호환 규칙
-keep class ai.onnxruntime.** { *; }

# [보관] MediaPipe Tasks Vision & Google Flogger R8 호환 규칙
# -keep class com.google.mediapipe.** { *; }
# -keep class com.google.common.flogger.** { *; }
-dontwarn com.google.mediapipe.proto.**
-dontwarn com.google.common.flogger.**
-dontwarn org.checkerframework.**
-dontwarn javax.lang.model.**
