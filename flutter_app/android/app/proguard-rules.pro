# Room은 생성된 *_Impl 클래스를 리플렉션으로 만든다 → R8이 지우면 시작하자마자 죽는다
# (WorkManager의 WorkDatabase_Impl: "Failed to create an instance of androidx.work.impl.WorkDatabase")
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
