# WorkManager (dipakai SDK Google Mobile Ads) memuat database Room hasil generate
# lewat refleksi. Tanpa aturan ini R8 membuang WorkDatabase_Impl dan aplikasi
# crash saat start: "Failed to create an instance of androidx.work.impl.WorkDatabase".
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class androidx.work.impl.** { *; }
