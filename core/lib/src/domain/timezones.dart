import 'package:timezone/data/latest.dart' as data;
import 'package:timezone/timezone.dart' as tz;

void initializeTakvimTimeZones() {
  if (!tz.timeZoneDatabase.isInitialized) data.initializeTimeZones();
}
