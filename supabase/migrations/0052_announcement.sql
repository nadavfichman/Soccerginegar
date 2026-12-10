-- ============================================================================
-- Migration 0052 — הודעה בולטת לכל השחקנים (ניתנת לעריכה ע"י אדמין)
-- ============================================================================
-- המגרש בשזרוע, צפי סיום אמצע ינואר — אין משחקים בינתיים. המשתמש רוצה
-- הודעה בולטת ויפה שתופיע לכל שחקן שנכנס לאפליקציה, לא מוסתרת מאחורי
-- שום כפתור-הרחבה. settings (שורה יחידה, id=1) כבר מחזיקה הגדרות-על
-- גלובליות — מתווספות לה שתי עמודות: announcement_text (הטקסט) ו-
-- announcement_active (האם להציג כרגע). הטבלה עצמה חסומה לגמרי ב-RLS
-- (כמו login_attempts) — גישה רק דרך שני ה-RPCs החדשים.

alter table settings add column if not exists announcement_text text;
alter table settings add column if not exists announcement_active boolean not null default false;

-- ציבורי לגמרי (כמו get_published_teams) — מחזיר תמיד את השורה, גם
-- כש-active=false, כדי שמסך העריכה של האדמין יוכל לטעון את הטקסט
-- הקיים גם כשההודעה כרגע כבויה. ההחלטה "להציג או לא" נשארת אצל
-- הלקוח (לפי announcement_active).
create or replace function get_announcement()
returns table(announcement_text text, announcement_active boolean)
language plpgsql security definer as $$
begin
  return query select s.announcement_text, s.announcement_active from settings s where s.id = 1;
end; $$;
grant execute on function get_announcement() to anon, authenticated;

-- require_admin רגיל (לא דורש דווקא סיסמת-על) — אותה רמת הרשאה כמו
-- רוב פעולות הניהול (למשל "פרסם כוחות לשחקנים").
create or replace function admin_set_announcement(input_text text, input_active boolean, input_pw text default null, input_phone text default null, input_pin text default null)
returns boolean language plpgsql security definer as $$
declare v_role text;
begin
  v_role := require_admin(input_pw, input_phone, input_pin);
  update settings set announcement_text = input_text, announcement_active = input_active where id = 1;
  perform log_admin_action(v_role, coalesce(input_phone,'super'), 'admin_set_announcement', jsonb_build_object('active', input_active));
  return true;
end; $$;

-- תוכן ראשוני — פעיל מיד כשה-SQL הזה רץ, בלי צורך להקליד מחדש בממשק.
update settings set
  announcement_text = '⚽ אין כרגע משחקים — המגרש בשזרוע, צפי סיום אמצע ינואר. 🛠️',
  announcement_active = true
where id = 1;
