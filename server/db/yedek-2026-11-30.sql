--
-- PostgreSQL database dump
--

\restrict Ne58C0uNBRTd4joAIElN1EhhQzDgAGgYDG3quXLLAxtKyrp8MoXacwI9ngJfEEA

-- Dumped from database version 17.12 (Debian 17.12-1.pgdg13+1)
-- Dumped by pg_dump version 17.12 (Debian 17.12-1.pgdg13+1)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: calendars; Type: TABLE; Schema: public; Owner: takvim
--

CREATE TABLE public.calendars (
    id text NOT NULL,
    name text NOT NULL,
    kind text NOT NULL,
    color text NOT NULL,
    sort_order integer DEFAULT 0 NOT NULL,
    CONSTRAINT calendars_kind_check CHECK ((kind = ANY (ARRAY['course'::text, 'personal'::text, 'work'::text])))
);


ALTER TABLE public.calendars OWNER TO takvim;

--
-- Name: recurrence_exceptions; Type: TABLE; Schema: public; Owner: takvim
--

CREATE TABLE public.recurrence_exceptions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    task_id uuid NOT NULL,
    occurrence_date date NOT NULL,
    type text NOT NULL,
    overrides jsonb,
    CONSTRAINT recurrence_exceptions_type_check CHECK ((type = ANY (ARRAY['cancelled'::text, 'modified'::text])))
);


ALTER TABLE public.recurrence_exceptions OWNER TO takvim;

--
-- Name: recurrence_rules; Type: TABLE; Schema: public; Owner: takvim
--

CREATE TABLE public.recurrence_rules (
    task_id uuid NOT NULL,
    frequency text NOT NULL,
    repeat_interval integer DEFAULT 1 NOT NULL,
    by_weekday text[],
    until date,
    CONSTRAINT recurrence_rules_frequency_check CHECK ((frequency = ANY (ARRAY['daily'::text, 'weekly'::text, 'monthly'::text]))),
    CONSTRAINT recurrence_rules_repeat_interval_check CHECK ((repeat_interval >= 1))
);


ALTER TABLE public.recurrence_rules OWNER TO takvim;

--
-- Name: tasks; Type: TABLE; Schema: public; Owner: takvim
--

CREATE TABLE public.tasks (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    title text NOT NULL,
    description text,
    start_at timestamp with time zone NOT NULL,
    end_at timestamp with time zone NOT NULL,
    timezone text NOT NULL,
    status text DEFAULT 'todo'::text NOT NULL,
    priority text DEFAULT 'medium'::text NOT NULL,
    calendar_id text NOT NULL,
    color text,
    location text,
    instructor text,
    reminder_minutes_before integer,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT tasks_check CHECK ((end_at > start_at)),
    CONSTRAINT tasks_priority_check CHECK ((priority = ANY (ARRAY['low'::text, 'medium'::text, 'high'::text]))),
    CONSTRAINT tasks_reminder_minutes_before_check CHECK ((reminder_minutes_before >= 0)),
    CONSTRAINT tasks_status_check CHECK ((status = ANY (ARRAY['todo'::text, 'in_progress'::text, 'done'::text, 'cancelled'::text]))),
    CONSTRAINT tasks_title_check CHECK (((length(title) >= 1) AND (length(title) <= 200)))
);


ALTER TABLE public.tasks OWNER TO takvim;

--
-- Name: templates; Type: TABLE; Schema: public; Owner: takvim
--

CREATE TABLE public.templates (
    id text NOT NULL,
    title text NOT NULL,
    duration_minutes integer NOT NULL,
    calendar_id text NOT NULL,
    color text,
    reminder_minutes_before integer,
    sort_order integer DEFAULT 0 NOT NULL,
    CONSTRAINT templates_duration_minutes_check CHECK ((duration_minutes > 0))
);


ALTER TABLE public.templates OWNER TO takvim;

--
-- Data for Name: calendars; Type: TABLE DATA; Schema: public; Owner: takvim
--

COPY public.calendars (id, name, kind, color, sort_order) FROM stdin;
cal-ders	Ders	course	#5DCAA5	1
cal-kisisel	Kişisel	personal	#7F77DD	2
cal-is	İş	work	#F0997B	3
\.


--
-- Data for Name: recurrence_exceptions; Type: TABLE DATA; Schema: public; Owner: takvim
--

COPY public.recurrence_exceptions (id, task_id, occurrence_date, type, overrides) FROM stdin;
18090f8d-b3d2-44fb-8688-f61f8e5e7259	57094145-1614-43bb-9843-4b34c2241e6e	2026-11-25	modified	{"status": "done"}
ad9de636-8825-4189-be40-1ceb4c0d0393	9e00f5a8-b8b1-4ed7-9fea-1d2bc0bbd06e	2026-11-28	cancelled	\N
\.


--
-- Data for Name: recurrence_rules; Type: TABLE DATA; Schema: public; Owner: takvim
--

COPY public.recurrence_rules (task_id, frequency, repeat_interval, by_weekday, until) FROM stdin;
f8a06270-19c7-40e2-a7f5-fa9ef589a997	weekly	1	{FR,SU}	2027-01-26
219c6118-2663-4916-ad6b-d31a14e44e55	weekly	1	{FR}	2027-01-26
433872eb-0d19-4e9b-867b-aa37318fc98c	weekly	1	{MO,SA}	2027-01-26
57094145-1614-43bb-9843-4b34c2241e6e	daily	2	\N	\N
9e00f5a8-b8b1-4ed7-9fea-1d2bc0bbd06e	daily	1	\N	\N
28a7dd15-4c3a-4353-9a89-0abc0f2e4365	monthly	1	\N	\N
\.


--
-- Data for Name: tasks; Type: TABLE DATA; Schema: public; Owner: takvim
--

COPY public.tasks (id, title, description, start_at, end_at, timezone, status, priority, calendar_id, color, location, instructor, reminder_minutes_before, created_at, updated_at) FROM stdin;
f8a06270-19c7-40e2-a7f5-fa9ef589a997	Matematik II	\N	2026-11-13 06:00:00+00	2026-11-13 08:00:00+00	Europe/Istanbul	todo	medium	cal-ders	\N	B-204	Doç. Dr. Yılmaz	15	2026-11-27 15:39:37.487874+00	2026-11-27 15:39:37.487874+00
219c6118-2663-4916-ad6b-d31a14e44e55	Fizik Lab	\N	2026-11-13 10:00:00+00	2026-11-13 12:00:00+00	Europe/Istanbul	todo	medium	cal-ders	\N	Lab-3	Dr. Kaya	\N	2026-11-27 15:39:37.512321+00	2026-11-27 15:39:37.512321+00
433872eb-0d19-4e9b-867b-aa37318fc98c	İngilizce	\N	2026-11-13 07:00:00+00	2026-11-13 09:00:00+00	Europe/Istanbul	todo	medium	cal-ders	\N	A-101	\N	\N	2026-11-27 15:39:37.520121+00	2026-11-27 15:39:37.520121+00
57094145-1614-43bb-9843-4b34c2241e6e	Spor	\N	2026-11-17 15:30:00+00	2026-11-17 16:30:00+00	Europe/Istanbul	todo	medium	cal-kisisel	\N	\N	\N	30	2026-11-27 15:39:37.527211+00	2026-11-27 15:39:37.527211+00
9e00f5a8-b8b1-4ed7-9fea-1d2bc0bbd06e	İlaç	\N	2026-10-28 18:00:00+00	2026-10-28 18:15:00+00	Europe/Istanbul	todo	medium	cal-kisisel	#ED93B1	\N	\N	0	2026-11-27 15:39:37.533359+00	2026-11-27 15:39:37.533359+00
28a7dd15-4c3a-4353-9a89-0abc0f2e4365	Faturaları öde	Elektrik, internet, telefon	2026-10-30 17:00:00+00	2026-10-30 17:30:00+00	Europe/Istanbul	todo	medium	cal-kisisel	#EF9F27	\N	\N	60	2026-11-27 15:39:37.539432+00	2026-11-27 15:39:37.539432+00
bc1f3e2f-8320-40f8-a504-1089c04f3e55	Kütüphane çalışması	Fizik lab raporunu bitir, 3. bölüm grafikleri	2026-11-27 08:00:00+00	2026-11-27 09:00:00+00	Europe/Istanbul	todo	medium	cal-kisisel	\N	\N	\N	30	2026-11-27 15:39:37.544916+00	2026-11-27 15:39:37.544916+00
ebe7eb39-ad4e-42fb-ace2-78cbf71104c7	Öğle arası	\N	2026-11-27 09:00:00+00	2026-11-27 10:00:00+00	Europe/Istanbul	todo	medium	cal-kisisel	#FAC775	\N	\N	\N	2026-11-27 15:39:37.549968+00	2026-11-27 15:39:37.549968+00
3836d514-9a97-4f08-8552-907599d70d91	Proje toplantısı	Sprint planı, online	2026-11-27 11:00:00+00	2026-11-27 12:00:00+00	Europe/Istanbul	todo	high	cal-is	\N	\N	\N	10	2026-11-27 15:39:37.554485+00	2026-11-27 15:39:37.554485+00
db93d6b7-f0bf-4b57-8481-69f7f6d90736	Alışveriş	Süt, ekmek, kahve	2026-11-28 13:00:00+00	2026-11-28 14:30:00+00	Europe/Istanbul	todo	medium	cal-kisisel	#ED93B1	\N	\N	\N	2026-11-27 15:39:37.55935+00	2026-11-27 15:39:37.55935+00
40cf9718-fba4-47c1-b0a0-10631625c9c9	Matematik vizesi	1–5. bölümler, hesap makinesi serbest	2026-12-02 07:00:00+00	2026-12-02 09:00:00+00	Europe/Istanbul	todo	high	cal-ders	#E24B4A	Amfi-1	\N	1440	2026-11-27 15:39:37.564627+00	2026-11-27 15:39:37.564627+00
07df91f2-c334-4648-a334-5cd5db33202f	Gece vardiyası	\N	2026-11-30 19:00:00+00	2026-12-01 03:00:00+00	Europe/Istanbul	todo	medium	cal-is	\N	Depo	\N	\N	2026-11-27 15:39:37.570263+00	2026-11-27 15:39:37.570263+00
\.


--
-- Data for Name: templates; Type: TABLE DATA; Schema: public; Owner: takvim
--

COPY public.templates (id, title, duration_minutes, calendar_id, color, reminder_minutes_before, sort_order) FROM stdin;
tpl-spor	Spor	60	cal-kisisel	\N	30	1
tpl-calis	Ders çalış	90	cal-kisisel	#85B7EB	10	2
tpl-alisveris	Alışveriş	45	cal-kisisel	#ED93B1	\N	3
tpl-toplanti	Toplantı	60	cal-is	\N	10	4
\.


--
-- Name: calendars calendars_pkey; Type: CONSTRAINT; Schema: public; Owner: takvim
--

ALTER TABLE ONLY public.calendars
    ADD CONSTRAINT calendars_pkey PRIMARY KEY (id);


--
-- Name: recurrence_exceptions recurrence_exceptions_pkey; Type: CONSTRAINT; Schema: public; Owner: takvim
--

ALTER TABLE ONLY public.recurrence_exceptions
    ADD CONSTRAINT recurrence_exceptions_pkey PRIMARY KEY (id);


--
-- Name: recurrence_exceptions recurrence_exceptions_task_id_occurrence_date_key; Type: CONSTRAINT; Schema: public; Owner: takvim
--

ALTER TABLE ONLY public.recurrence_exceptions
    ADD CONSTRAINT recurrence_exceptions_task_id_occurrence_date_key UNIQUE (task_id, occurrence_date);


--
-- Name: recurrence_rules recurrence_rules_pkey; Type: CONSTRAINT; Schema: public; Owner: takvim
--

ALTER TABLE ONLY public.recurrence_rules
    ADD CONSTRAINT recurrence_rules_pkey PRIMARY KEY (task_id);


--
-- Name: tasks tasks_pkey; Type: CONSTRAINT; Schema: public; Owner: takvim
--

ALTER TABLE ONLY public.tasks
    ADD CONSTRAINT tasks_pkey PRIMARY KEY (id);


--
-- Name: templates templates_pkey; Type: CONSTRAINT; Schema: public; Owner: takvim
--

ALTER TABLE ONLY public.templates
    ADD CONSTRAINT templates_pkey PRIMARY KEY (id);


--
-- Name: tasks_start_at_idx; Type: INDEX; Schema: public; Owner: takvim
--

CREATE INDEX tasks_start_at_idx ON public.tasks USING btree (start_at);


--
-- Name: recurrence_exceptions recurrence_exceptions_task_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: takvim
--

ALTER TABLE ONLY public.recurrence_exceptions
    ADD CONSTRAINT recurrence_exceptions_task_id_fkey FOREIGN KEY (task_id) REFERENCES public.tasks(id) ON DELETE CASCADE;


--
-- Name: recurrence_rules recurrence_rules_task_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: takvim
--

ALTER TABLE ONLY public.recurrence_rules
    ADD CONSTRAINT recurrence_rules_task_id_fkey FOREIGN KEY (task_id) REFERENCES public.tasks(id) ON DELETE CASCADE;


--
-- Name: tasks tasks_calendar_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: takvim
--

ALTER TABLE ONLY public.tasks
    ADD CONSTRAINT tasks_calendar_id_fkey FOREIGN KEY (calendar_id) REFERENCES public.calendars(id);


--
-- Name: templates templates_calendar_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: takvim
--

ALTER TABLE ONLY public.templates
    ADD CONSTRAINT templates_calendar_id_fkey FOREIGN KEY (calendar_id) REFERENCES public.calendars(id);


--
-- PostgreSQL database dump complete
--

\unrestrict Ne58C0uNBRTd4joAIElN1EhhQzDgAGgYDG3quXLLAxtKyrp8MoXacwI9ngJfEEA

