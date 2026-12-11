import '../models/calendar_layer.dart';

const defaultCalendars = [
  CalendarLayer(id: 'cal-ders', name: 'Ders', kind: 'course', color: '#5DCAA5'),
  CalendarLayer(id: 'cal-kisisel', name: 'Kişisel', kind: 'personal', color: '#7F77DD'),
  CalendarLayer(id: 'cal-is', name: 'İş', kind: 'work', color: '#F0997B'),
];

const defaultTemplates = [
  TaskTemplate(
    id: 'tpl-spor',
    title: 'Spor',
    durationMinutes: 60,
    calendarId: 'cal-kisisel',
    color: null,
    reminderMinutesBefore: 30,
  ),
  TaskTemplate(
    id: 'tpl-calis',
    title: 'Ders çalış',
    durationMinutes: 90,
    calendarId: 'cal-kisisel',
    color: '#85B7EB',
    reminderMinutesBefore: 10,
  ),
  TaskTemplate(
    id: 'tpl-alisveris',
    title: 'Alışveriş',
    durationMinutes: 45,
    calendarId: 'cal-kisisel',
    color: '#ED93B1',
    reminderMinutesBefore: null,
  ),
  TaskTemplate(
    id: 'tpl-toplanti',
    title: 'Toplantı',
    durationMinutes: 60,
    calendarId: 'cal-is',
    color: null,
    reminderMinutesBefore: 10,
  ),
];
