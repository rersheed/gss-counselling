-- 0003: Career interest assessment, rule-based career recommendation and
-- educational requirements for careers.
-- Safe to run once on a project that already has 0001 and 0002.

-- ---------------------------------------------------------------------------
-- 1. Extra career information
-- ---------------------------------------------------------------------------
-- interest_codes : the one or two interest areas (Holland's RIASEC letters) a career fits best,
--                  most important first: R Realistic, I Investigative, A Artistic,
--                  S Social, E Enterprising, C Conventional.
-- skill_tags     : skills from the fixed list used by the assessment (see the app).
-- utme_subjects  : the four JAMB UTME subjects usually required.
-- olevel_requirements : the usual O'level (SSCE/NECO) requirement in words.
alter table public.careers
  add column if not exists interest_codes text[] not null default '{}',
  add column if not exists skill_tags text[] not null default '{}',
  add column if not exists utme_subjects text[] not null default '{}',
  add column if not exists olevel_requirements text
    check (olevel_requirements is null or char_length(olevel_requirements) <= 600);

alter table public.careers drop constraint if exists careers_interest_codes_check;
alter table public.careers add constraint careers_interest_codes_check
  check (interest_codes <@ array['R','I','A','S','E','C']::text[] and cardinality(interest_codes) <= 2);

alter table public.careers drop constraint if exists careers_skill_tags_check;
alter table public.careers add constraint careers_skill_tags_check
  check (skill_tags <@ array['numbers','science','writing','speaking','helping','creative',
                             'hands','organising','computers','leading']::text[]);

-- Starter values for the 15 careers seeded in 0002. These are general guidance written for
-- the project; the counsellor must confirm them against the current JAMB brochure.
update public.careers c set
  interest_codes = v.codes, skill_tags = v.tags, utme_subjects = v.utme, olevel_requirements = v.olevel
from (values
  ('Medicine and Surgery', array['I','S'], array['science','helping'],
   array['Use of English','Biology','Chemistry','Physics'],
   'Five credits at not more than two sittings in English Language, Mathematics, Biology, Chemistry and Physics.'),
  ('Nursing', array['S','I'], array['helping','science'],
   array['Use of English','Biology','Chemistry','Physics'],
   'Five credits in English Language, Mathematics, Biology, Chemistry and Physics.'),
  ('Pharmacy', array['I','C'], array['science','numbers','organising'],
   array['Use of English','Biology','Chemistry','Physics'],
   'Five credits in English Language, Mathematics, Biology, Chemistry and Physics.'),
  ('Computer Science and Software Development', array['I','R'], array['computers','numbers'],
   array['Use of English','Mathematics','Physics','One of Chemistry, Biology or Economics'],
   'Five credits including English Language, Mathematics and Physics, plus two other science subjects.'),
  ('Civil Engineering', array['R','I'], array['numbers','hands','science'],
   array['Use of English','Mathematics','Physics','Chemistry'],
   'Five credits in English Language, Mathematics, Physics, Chemistry and one other science or technical subject.'),
  ('Agriculture', array['R','I'], array['hands','science'],
   array['Use of English','Chemistry','Biology or Agricultural Science','Physics or Mathematics'],
   'Five credits including English Language, Mathematics, Chemistry and Biology or Agricultural Science.'),
  ('Law', array['E','S'], array['speaking','writing','leading'],
   array['Use of English','Literature in English','Two Arts or Social Science subjects'],
   'Five credits including English Language, Literature in English and Mathematics, plus two Arts or Social Science subjects.'),
  ('Mass Communication and Journalism', array['A','E'], array['writing','speaking','creative'],
   array['Use of English','Literature in English','Two Arts or Social Science subjects'],
   'Five credits including English Language, Literature in English and Mathematics.'),
  ('Teaching', array['S','A'], array['helping','speaking','organising'],
   array['Use of English','Three subjects related to the teaching subject'],
   'Five credits including English Language, Mathematics and the subject you want to teach.'),
  ('Islamic and Arabic Studies', array['S','A'], array['writing','speaking','helping'],
   array['Use of English','Islamic Studies','Arabic','One Arts or Social Science subject'],
   'Five credits including English Language, Islamic Studies and Arabic.'),
  ('Accounting', array['C','E'], array['numbers','organising'],
   array['Use of English','Mathematics','Economics','One Commercial or Social Science subject'],
   'Five credits including English Language, Mathematics and Economics.'),
  ('Business Administration', array['E','C'], array['leading','organising','speaking'],
   array['Use of English','Mathematics','Economics','One Commercial or Social Science subject'],
   'Five credits including English Language, Mathematics and Economics.'),
  ('Banking and Finance', array['C','E'], array['numbers','organising'],
   array['Use of English','Mathematics','Economics','One Commercial or Social Science subject'],
   'Five credits including English Language, Mathematics and Economics.'),
  ('Electrical Installation', array['R','C'], array['hands','science'],
   array['Use of English','Mathematics','Physics','Chemistry'],
   'Technical college (NABTEB) or apprenticeship route, or a polytechnic ND in Electrical Engineering, which usually needs five credits including English Language, Mathematics and Physics. The UTME subjects shown are for the polytechnic route.'),
  ('Fashion Design and Tailoring', array['A','R'], array['creative','hands'],
   array[]::text[],
   'Apprenticeship or technical college route, or a polytechnic ND, which usually needs five credits including English Language and Mathematics. UTME subjects vary by institution; check the JAMB brochure.')
) as v(title, codes, tags, utme, olevel)
where c.title = v.title;

-- ---------------------------------------------------------------------------
-- 2. Assessment results
-- ---------------------------------------------------------------------------
-- One row each time a student completes the career assessment. The scores are computed in the
-- app (rule-based, see lib/services/recommender.dart) and stored so the student and the
-- counsellor can look back at them. No automatic decision is taken from them.
create table if not exists public.career_assessments (
  id            bigint generated always as identity primary key,
  student_id    uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  interest_scores jsonb not null,           -- {"R":0.5,"I":0.88,...}, each 0..1
  skills        text[] not null default '{}',
  grades        jsonb not null default '{}', -- {"Mathematics":"B3",...}
  results       jsonb not null default '[]', -- [{"career_id":1,"title":"...","score":82}, ...] top results
  created_at    timestamptz not null default now()
);
create index if not exists career_assessments_student_idx on public.career_assessments (student_id, created_at desc);

alter table public.career_assessments enable row level security;

drop policy if exists "student reads own assessments" on public.career_assessments;
create policy "student reads own assessments" on public.career_assessments
  for select using (student_id = auth.uid());

drop policy if exists "student saves own assessment" on public.career_assessments;
create policy "student saves own assessment" on public.career_assessments
  for insert with check (student_id = auth.uid() and public.my_role() = 'student');

drop policy if exists "staff read assessments" on public.career_assessments;
create policy "staff read assessments" on public.career_assessments
  for select using (public.is_staff());

grant select, insert on public.career_assessments to authenticated;
