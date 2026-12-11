-- קוד כניסה חליפי שהאדמין מפיק (בלי מייל) — לשחקן שלא מצליח לקבל/להקליד
-- קוד אימות במייל (למשל אין לו מייל פעיל). שימוש נדיר, רק כשהשחקן פונה
-- אישית לאדמין (ר' שיחה עם המשתמש). לא מוצג כאפשרות גלויה בשום מקום
-- בצד השחקן — JoinScreen הרגיל (עם מייל) ממשיך לעבוד בדיוק כמו היום.
--
-- עיקרון: השחקן עדיין מקבל session אמיתי ב-Supabase Auth (auth.uid()),
-- רק לא דרך מייל — דרך signInAnonymously() בצד הקליינט. redeem_player_relink_code
-- מקשרת את ה-auth.uid() האנונימי הזה לרשומת השחקן, בדיוק כמו שהמייל+טלפון
-- כבר מקשרים session חדש לרשומה קיימת ב-submit_player_request.
--
-- דרישה חיצונית (לא כאן): יש להפעיל Authentication → Providers →
-- Anonymous Sign-ins בדשבורד של Supabase לפני השימוש הראשון.

create table if not exists player_relink_codes (
  id bigint generated always as identity primary key,
  player_id text not null references players(id) on delete cascade,
  code text not null,
  created_at timestamptz not null default now(),
  used_at timestamptz,
  expires_at timestamptz not null default (now() + interval '24 hours')
);
alter table player_relink_codes enable row level security;
-- בלי שום policy/grant select — נגישה אך ורק דרך שתי ה-RPCs למטה
-- (security definer), בדיוק כמו player_grades/game_teams/game_round_summary.

-- אדמין-על בלבד (כמו admin_add_player/admin_set_player_grade שהוא מאחד
-- לפעולה אחת). אם הטלפון כבר שייך לשחקן קיים — רק מפיק קוד, לא נוגע
-- בשאר שדות הרשומה הקיימת. אם הטלפון חדש — יוצר שחקן חדש מאושר ישירות
-- (אין "בקשה ממתינה" — אדמין כבר מאשרר את הפרטים ידנית), עם כל הפרטים
-- שהוזנו, כולל ציון אם סופק.
create or replace function admin_create_player_relink_code(
  input_name text, input_phone text,
  input_is_ganigari boolean, input_is_vatik boolean, input_group text,
  input_grade integer, -- אופציונלי, 1-99, null = לא נקבע
  input_pw text
)
returns text language plpgsql security definer as $$
declare v_role text; v_code text; v_player_id text; v_is_new boolean := false;
begin
  v_role := require_admin(input_pw, null, null);
  if v_role <> 'super' then raise exception 'not_authorized'; end if;

  select id into v_player_id from players where phone = input_phone;
  if v_player_id is null then
    v_is_new := true;
    v_player_id := 'p'||floor(extract(epoch from now())*1000)::text;
    insert into players (id, name, phone, is_ganigari, is_vatik, player_group)
      values (v_player_id, input_name, input_phone, input_is_ganigari, input_is_vatik, coalesce(input_group,'primary'));
    if input_grade is not null then
      if input_grade < 1 or input_grade > 99 then raise exception 'grade_out_of_range'; end if;
      insert into player_grades (player_id, grade) values (v_player_id, input_grade);
    end if;
  end if;

  v_code := lpad(floor(random()*1000000)::text, 6, '0');
  insert into player_relink_codes (player_id, code) values (v_player_id, v_code);
  perform log_admin_action('super', 'super', 'admin_create_player_relink_code', jsonb_build_object('player_id', v_player_id, 'new_player', v_is_new));
  return v_code;
end; $$;

-- בדיקה בלבד (לא מנצלת את הקוד) — נקראת מהקליינט *לפני* signInAnonymously(),
-- כדי לא ליצור session (ולהחליף בטעות את מסך JoinScreen) על קוד שגוי.
-- בלי auth.uid() כלל — זמינה לגמרי לפני שיש session.
create or replace function check_player_relink_code(input_phone text, input_code text)
returns boolean language plpgsql security definer as $$
begin
  return exists (
    select 1 from player_relink_codes prc
    join players p on p.id = prc.player_id
    where p.phone = input_phone and prc.code = input_code
      and prc.used_at is null and prc.expires_at > now()
  );
end; $$;

-- נקראת מהקליינט אחרי signInAnonymously() (ר' JoinScreen ב-index.html),
-- ורק אחרי שהקוד כבר אומת דרך check_player_relink_code למעלה. בלי
-- require_admin בכוונה — זו פעולה שהשחקן עצמו מבצע; ההרשאה היא הקוד
-- התקף עצמו.
create or replace function redeem_player_relink_code(input_phone text, input_code text)
returns text language plpgsql security definer as $$
declare v_uid uuid; v_player_id text;
begin
  v_uid := auth.uid();
  if v_uid is null then return 'not_authenticated'; end if;

  select prc.player_id into v_player_id
  from player_relink_codes prc
  join players p on p.id = prc.player_id
  where p.phone = input_phone and prc.code = input_code
    and prc.used_at is null and prc.expires_at > now()
  order by prc.created_at desc limit 1;

  if v_player_id is null then return 'invalid_code'; end if;

  update players set auth_user_id = v_uid where id = v_player_id;
  update player_relink_codes set used_at = now() where player_id = v_player_id and code = input_code;
  return 'ok';
end; $$;
