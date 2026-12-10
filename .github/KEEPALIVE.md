# שומר-חיים (keepalive) לריפו הזה

הקובץ הזה לא משפיע על האפליקציה בכלל — הוא קיים אך ורק כדי שיהיה
"פעילות" תקופתית בריפו (commit), כי GitHub משבית אוטומטית תזמונים
(cron) של GitHub Actions בריפו שאין בו שום פעילות (push/commit) במשך
60 יום. בלי זה, ה-job היומי ש"מעיר" את Supabase (ר' `.github/workflows/smoke-test.yml`,
"Ping Supabase to prevent free-tier auto-pause") עצמו היה עלול
להיעצר בשקט אחרי כחודשיים בלי שום commit אחר בריפו.

מעודכן אוטומטית בערך פעם בשבועיים ע"י scheduled task.

Last heartbeat: 2026-12-10T00:00:00Z
